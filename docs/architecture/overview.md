# Architecture overview

## Hardware

One small-form-factor PC runs Proxmox VE: a 4-core, 4-thread desktop CPU and 64 GB
of RAM, an NVMe drive for VM system disks (LVM-thin) and a two-disk ZFS mirror for
bulk data and backups. There is no second node: **a hardware failure takes every
service down**, and nothing here claims high availability.

The CPU, not memory, is the scarce resource. Earlier load tests showed that heavy
backup I/O on the ZFS pool can raise latency for everything on the host, which is
why latency-sensitive disks (databases, etcd, Git) are placed on NVMe.

## Layers

| Layer | Tool | Owns |
|---|---|---|
| Virtual machines | Terraform, `bpg/proxmox` | VM shape, disks, network, first-boot cloud-init |
| Guest configuration | Ansible | Everything inside the guest after first boot |
| Applications (next) | Kubernetes + GitOps | Workloads, rolled out from Git |
| Observability (next) | Prometheus, Grafana, Alertmanager | Metrics, dashboards, alerts |

Each resource has exactly one owner. Terraform ignores cloud-init and power state
after creation so that it never fights Ansible or an operator's intentional stop.

## Backups

VM backups are vzdump archives on a separate disk, taken twice a day by a systemd
timer on the Proxmox host. Application databases are additionally dumped inside
their VMs before each update. Off-site copies are not in place yet.

## What is deliberately not here

- Real IP addresses, hostnames, domains and credentials. Examples use the
  documentation ranges `192.0.2.0/24` and `lab.example`.
- Services that still run outside this repository (see the README status note).
