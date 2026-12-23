#!/usr/bin/env python3
"""Write Proxmox metrics that node_exporter does not have: thin pools, SMART and VMs.

Runs as root on the Proxmox host. Installation is in scripts/README.md.
"""

import json
import os
import subprocess
import tempfile
import time

OUT = "/var/lib/prometheus/node-exporter/homelab_proxmox.prom"
SMART_CACHE = "/run/homelab-smart.json"
SMART_AGE = 30 * 60
# ATA attributes that count bad sectors: reallocated, pending, uncorrectable.
BAD_SECTORS = {5, 197, 198}

HELP = {
    "homelab_thinpool_used_ratio": "Used part of an LVM thin pool, 0 to 1.",
    "homelab_disk_healthy": "1 if the disk passes its own SMART check.",
    "homelab_disk_bad_sectors": "Reallocated, pending and uncorrectable sectors, or NVMe media errors.",
    "homelab_disk_wear_ratio": "Used part of the rated NVMe life, 0 to 1.",
    "homelab_disk_temperature_celsius": "Disk temperature.",
    "homelab_vm_running": "1 if the VM runs.",
    "homelab_vm_onboot": "1 if the VM starts with the host.",
    "homelab_vm_cpu_ratio": "Used part of the CPU cores of the VM, 0 to 1.",
    "homelab_vm_memory_bytes": "Memory used by the VM.",
    "homelab_proxmox_metrics_timestamp_seconds": "When these metrics were written.",
}


def run(*args, check=True):
    return subprocess.run(args, stdout=subprocess.PIPE, check=check, timeout=60).stdout


def thin_pools():
    report = json.loads(run("lvs", "--reportformat", "json", "--select", "lv_attr=~^t",
                            "-o", "vg_name,lv_name,data_percent,metadata_percent"))
    for pool in report["report"][0]["lv"]:
        name = f"{pool['vg_name']}/{pool['lv_name']}"
        for kind in ("data", "metadata"):
            yield "homelab_thinpool_used_ratio", {"pool": name, "kind": kind}, float(pool[f"{kind}_percent"]) / 100


def read_disk(path):
    # smartctl uses the exit code for warnings too, so only the JSON counts.
    # "-n standby" does not wake a sleeping disk.
    data = json.loads(run("smartctl", "-n", "standby", "-j", "-i", "-H", "-A", path, check=False))
    if "smart_status" not in data:
        return None
    disk = {"healthy": int(data["smart_status"]["passed"]),
            "temperature": data.get("temperature", {}).get("current")}
    nvme = data.get("nvme_smart_health_information_log")
    if nvme:
        disk["bad"] = nvme["media_errors"]
        disk["wear"] = nvme["percentage_used"] / 100
    else:
        table = data.get("ata_smart_attributes", {}).get("table", [])
        disk["bad"] = sum(a["raw"]["value"] for a in table if a["id"] in BAD_SECTORS)
    return f"{data.get('model_name', 'disk')} {data.get('serial_number', path)[-4:]}", disk


def disks():
    try:
        with open(SMART_CACHE) as file:
            cache = json.load(file)
    except (OSError, ValueError):
        cache = {"time": 0, "disks": {}}
    if time.time() - cache["time"] > SMART_AGE:
        listed = json.loads(run("lsblk", "-J", "-d", "-o", "NAME,TYPE,TRAN"))["blockdevices"]
        present = {}
        for device in listed:
            if device["type"] != "disk" or not device["tran"]:
                continue
            path = f"/dev/{device['name']}"
            found = read_disk(path)
            if found:
                present[path] = found
            elif path in cache["disks"]:
                present[path] = cache["disks"][path]
        cache = {"time": time.time(), "disks": present}
        with open(SMART_CACHE, "w") as file:
            json.dump(cache, file)
    for name, disk in cache["disks"].values():
        labels = {"disk": name}
        yield "homelab_disk_healthy", labels, disk["healthy"]
        yield "homelab_disk_bad_sectors", labels, disk["bad"]
        if disk.get("wear") is not None:
            yield "homelab_disk_wear_ratio", labels, disk["wear"]
        if disk.get("temperature") is not None:
            yield "homelab_disk_temperature_celsius", labels, disk["temperature"]


def starts_with_host(vmid):
    # Snapshots follow the current settings as [sections].
    with open(f"/etc/pve/qemu-server/{vmid}.conf") as file:
        current = file.read().split("\n[")[0]
    return int("onboot: 1" in current.splitlines())


def vms():
    node = os.uname().nodename.split(".")[0]
    for vm in json.loads(run("pvesh", "get", "/cluster/resources", "--type", "vm", "--output-format", "json")):
        if vm["type"] != "qemu" or vm["node"] != node or vm.get("template"):
            continue
        labels = {"vm": vm["name"], "vmid": str(vm["vmid"])}
        running = vm["status"] == "running"
        yield "homelab_vm_running", labels, int(running)
        yield "homelab_vm_onboot", labels, starts_with_host(vm["vmid"])
        if running:
            yield "homelab_vm_cpu_ratio", labels, vm["cpu"]
            yield "homelab_vm_memory_bytes", labels, vm["mem"]


def main():
    samples = {}
    for source in (thin_pools, disks, vms):
        for name, labels, value in source():
            text = ",".join(f"{key}={json.dumps(val)}" for key, val in labels.items())
            samples.setdefault(name, []).append(f"{name}{{{text}}} {value}")
    stamp = "homelab_proxmox_metrics_timestamp_seconds"
    samples[stamp] = [f"{stamp} {int(time.time())}"]
    # A rename is atomic, so node_exporter never reads half a file.
    with tempfile.NamedTemporaryFile("w", dir=os.path.dirname(OUT), delete=False) as file:
        for name, lines in samples.items():
            file.write(f"# HELP {name} {HELP[name]}\n# TYPE {name} gauge\n" + "\n".join(lines) + "\n")
        os.fchmod(file.fileno(), 0o644)
    os.replace(file.name, OUT)


if __name__ == "__main__":
    main()
