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
| Database | PostgreSQL | One database and user per application, no clients yet |
| Applications (planned) | Kubernetes + GitOps | Workloads, rolled out from Git |
| Metrics | Prometheus, node_exporter | CPU, memory, disk and network of each managed VM |
| Logs (not deployed yet) | Loki, Alloy | Journal of each managed VM and NGINX logs, kept for 30 days |
| Dashboards | Grafana | Host overview, provisioned from files |
| Probes (not deployed yet) | blackbox_exporter | HTTP, TLS and DNS checks from `web_services` |
| Alerts (not deployed yet) | Alertmanager | Prometheus alerts sent to Telegram |

Each resource has exactly one owner. Terraform ignores cloud-init and power state
after creation so that it never fights Ansible or an operator's intentional stop.

## Backups

The host backup job uses an explicit list of VMIDs, so every new VM has to
be added to it. All VMs managed here are on the list. The database VM
also dumps its databases every day. A restore of a whole VM is still planned. Terraform
state is local to each environment and needs a separate backup.
