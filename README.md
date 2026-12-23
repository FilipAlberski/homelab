# homelab

Terraform provisions Rocky Linux VMs on a single Proxmox node. Ansible
configures the guests and runs DNS checks from the control machine.

**Four production VMs** run BIND9, NGINX, Prometheus with Grafana, and
PostgreSQL, which has no clients yet. VPN
clients use the BIND9 server for local names. NGINX serves Grafana and one
service on a hand-managed VM over HTTPS. Next steps are on the
[roadmap](docs/roadmap.md).

## What I verified

- A second Terraform plan showed no changes after the VM was created.
- Two consecutive Ansible runs reported `changed=0`.
- BIND9 returned the expected local A records and NXDOMAIN for a missing
  name. External lookups also worked after a cache flush.
- SSH accepted the automation key and rejected direct root login.
- NGINX returned the test backend for its name, 404 for unknown names, and
  the backend port was closed from the network. SELinux stayed enforcing.
- A Let's Encrypt wildcard certificate from the DNS-01 challenge verified
  without `-k`. Only TLS 1.2 and 1.3 were accepted, HTTP/2 was negotiated, an
  unknown TLS name was refused, and a renewal dry run reloaded NGINX.

## Architecture

```mermaid
flowchart LR
  TF[Terraform] -->|API| PVE[Proxmox]
  PVE -->|Clone cloud-init template| VM[Rocky Linux VM]
  AN[Ansible] -->|SSH| VM
  VM --> DNS[BIND9]
  VM --> PROXY[NGINX]
  VM --> MON[Prometheus and Grafana]
  VM --> DB[PostgreSQL]
  CLIENT[VPN clients] -->|Split DNS| DNS
  CLIENT -->|HTTP by host name| PROXY
```

See the [host layout](docs/architecture/overview.md) and
[network](docs/networking/overview.md).

## Repository layout

```
terraform/
  modules/proxmox-vm/      one VM cloned from a cloud-init template
  environments/{lab,prod}/ separate state, VM maps and plans
  environments/aws*/       a Route 53 test zone with GitHub OIDC, not deployed yet
ansible/
  inventories/{lab,prod}/  separate example inventories
  playbooks/site.yml       baseline for every host, BIND9 on dns, NGINX on proxy
  molecule/                role tests in Rocky Linux containers
  roles/common/            timezone, chrony, firewalld, security updates, SSH hardening
  roles/bind/              BIND9 zones and local overrides, checked before every reload
  roles/nginx/             NGINX routing by host name, unknown names get 404
  roles/node_exporter/     host metrics, readable only by the monitoring server
  roles/prometheus/        Prometheus for every managed host, reached over an SSH tunnel
  roles/alertmanager/      Prometheus alerts sent to Telegram, off by default
  roles/blackbox_exporter/ probes of every web service and the DNS server
  roles/loki/              central logs, readable only by managed hosts
  roles/alloy/             sends the journal and NGINX logs to Loki
  roles/grafana_repo/      signed package source for Loki and Alloy
  roles/grafana/           Grafana with a host dashboard, behind NGINX
  roles/postgresql/        PostgreSQL with one database and user per application
  roles/certbot/           Let's Encrypt with Cloudflare DNS-01 and automatic renewal
kubernetes/                staging manifests for Traefik, Argo CD and one app
docs/
  architecture/  networking/  runbooks/  roadmap.md
```

## Getting started

Use Terraform >= 1.9, Ansible core >= 2.18, ansible-lint, yamllint, TFLint,
GNU Make, `dig` and promtool or Docker.
Run `make deps` and `make check` to validate both environments without
access to Proxmox. Provider and collection downloads may need Internet access.
`make molecule` runs four scenarios in containers and needs Docker, see
[role tests](ansible/molecule/README.md). Pull requests are also scanned with
Gitleaks and Trivy (`make secrets-scan`, `make misconfig-scan`).

`ENV=lab` is the default. Use `ENV=prod` explicitly for production.
Each has its own local state, saved plan, variables and Ansible inventory.
Keep VMIDs and IPs unique across environments. Existing hand-managed VMs
stay outside both inventories.

See [Provision a VM](docs/runbooks/provision-vm.md) for the deployment steps
and [console access](ansible/roles/common/README.md#console-passwords) for
optional password management with 1Password.

## License

MIT
