# Architecture overview

One Proxmox node hosts the VMs. It has four CPU cores, 64 GB of RAM,
NVMe storage for VM disks and a separate storage pool for backups.
A host outage affects every VM.

## Layers

| Layer | Tool | Owns |
|---|---|---|
| Virtual machines | Terraform, `bpg/proxmox` | VM shape, disks, network, first-boot cloud-init |
| Guest configuration | Ansible | Everything inside the guest after first boot |
| Internal DNS | BIND9 | Local A records, recursive queries and DNSSEC validation |
| Reverse proxy | NGINX | Routing by host name, 404 for unknown names, TLS |
| Certificates | Certbot | Let's Encrypt via Cloudflare DNS-01, renewal timer |
| Applications (planned) | Kubernetes + GitOps | Workloads, rolled out from Git |
| Observability (planned) | Prometheus, Grafana, Alertmanager | Metrics, dashboards, alerts |

Each resource has exactly one owner. Terraform ignores cloud-init and power state
after creation so that it never fights Ansible or an operator's intentional stop.

## Backups

The host backup job uses an explicit list of VMIDs, so every new VM has to
be added to it. The DNS and proxy VMs are on the list; a restore in isolation
is still planned. Terraform
state is local to each environment and needs a separate backup.
