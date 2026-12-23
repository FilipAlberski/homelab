# Architecture overview

One Proxmox node hosts all VMs. It has four CPU cores, 64 GB of RAM, NVMe
storage for VM disks and separate disks for backups. When the node is down,
everything is down.

## Who owns what

| Layer | Tool | Owns |
|---|---|---|
| Virtual machines | [Terraform](../../terraform/modules/proxmox-vm/README.md) | CPU, memory, disks, network and the first boot |
| Every guest | Ansible, [common](../../ansible/roles/common/README.md) | Firewall, SSH, time, security updates |
| Services | Ansible, one [role](../../ansible/roles) each | Packages, configuration and checks after a change |

Each setting has one owner. Terraform ignores cloud-init and the power state
after creation, so it does not undo what Ansible or I changed later.

The Proxmox node itself and a few older VMs are managed by hand and are not in
this repository. The node only has `node_exporter` installed for metrics.

## Monitoring

```mermaid
flowchart LR
  subgraph vms[Every managed VM]
    NODE[node_exporter]
    ALLOY[Alloy]
  end
  subgraph mon[monitoring-01]
    PROM[Prometheus]
    BB[blackbox_exporter]
    AM[Alertmanager]
    GRAF[Grafana]
  end
  PROM -->|host metrics| NODE
  PROM -->|PostgreSQL metrics| DB[db-01]
  PROM -->|host and backup metrics| PVE[Proxmox node]
  PROM -->|asks for probes| BB
  BB -->|HTTPS| PROXY[proxy-01]
  BB -->|DNS| DNS[dns-01]
  PROM -->|alerts| AM
  AM --> TG[Telegram]
  ALLOY -->|journal, NGINX logs| LOKI[Loki on logging-01]
  GRAF -->|queries| PROM
  GRAF -->|queries| LOKI
```

Arrows show who opens the connection. The
[alert rules](../../ansible/roles/prometheus/files/rules) cover services, DNS,
the certificate, hosts, PostgreSQL and backups. If `monitoring-01` or the whole
node goes down, no alert is sent.

## Backups

- **VMs:** a script on the Proxmox node backs up a fixed list of VMs to two
  disks and compares checksums. A new VM has to be added to the list by hand.
- **Databases:** `db-01` also dumps every database once a day and keeps 14 days.
- **Off-site:** `mgmt-01` sends the dumps and my files, with the Terraform state,
  to object storage every day. They are [encrypted](../../ansible/roles/offsite_backup/README.md)
  before they leave the lab.

The VM backups are in the same place as the server. After a fire or theft I would
build the VMs again from this repository and load the off-site data. Loading a
dump from the off-site copy is tested. A restore of a whole VM is
[prepared](../runbooks/restore-vm.md), but not done yet.
