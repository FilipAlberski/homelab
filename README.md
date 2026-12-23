# homelab

[![check](https://github.com/FilipAlberski/homelab/actions/workflows/check.yml/badge.svg?branch=main)](https://github.com/FilipAlberski/homelab/actions/workflows/check.yml)

My home lab on one Proxmox node, kept as code. Terraform creates Rocky Linux
VMs and Ansible configures everything inside them. I run it at home and learn
DevOps on it.

Six VMs managed from this repository run services:

| VM | Runs | Used for |
|---|---|---|
| `dns-01` | BIND9 | Local names for VPN clients |
| `proxy-01` | NGINX, Certbot | HTTPS for Grafana and Envelopr |
| `monitoring-01` | Prometheus, Alertmanager, blackbox_exporter, Grafana | Metrics, probes, dashboards, alerts to Telegram |
| `logging-01` | Loki | Logs of every managed VM, sent by Alloy |
| `db-01` | PostgreSQL | Envelopr data and daily dumps |
| `mgmt-01` | restic | Encrypted [off-site copies](ansible/roles/offsite_backup/README.md) of the dumps and my files |

Three more VMs, `k8s-cp-01`, `k8s-worker-01` and `k8s-worker-02`, form a small
[Kubernetes cluster](ansible/roles/kubeadm/README.md). It runs two copies of
[Envelopr](kubernetes/README.md#production) behind Traefik, one on each worker. AWS and a restore of a whole VM are not done. The
[roadmap](docs/roadmap.md) shows the status of each step.

## Architecture

```mermaid
flowchart LR
  subgraph pc[My computer]
    TF[Terraform]
    AN[Ansible]
  end
  TF -->|Proxmox API| PVE[Proxmox node]
  PVE -->|clones a template| VMS[VMs]
  AN -->|SSH| VMS
```

```mermaid
flowchart LR
  CLIENT[VPN client] -->|1. asks for a name| DNS[dns-01]
  CLIENT -->|2. HTTPS| PROXY[proxy-01]
  PROXY --> GRAFANA[Grafana on monitoring-01]
  PROXY --> TRAEFIK[Traefik] --> APP[Envelopr] -->|TLS| DB[PostgreSQL on db-01]
```

More detail: [layers, monitoring and backups](docs/architecture/overview.md),
[network](docs/networking/overview.md).

## From a change to a running service

Grafana was added this way in [#5](https://github.com/FilipAlberski/homelab/pull/5).
The container tests and scans came later, in
[#9](https://github.com/FilipAlberski/homelab/pull/9).

1. The code goes to a branch and a pull request. GitHub runs the checks below.
   `main` accepts only pull requests with a green `check` job.
2. Real addresses stay out of Git. In my private inventory I add one entry for
   the service:

   ```yaml
   web_services:
     - { name: grafana, upstream: "http://192.0.2.220:3000", tls: true, check_path: /api/health }
   ```

   A small [filter](ansible/playbooks/filter_plugins/web_services.py) turns it
   into a DNS record, an NGINX site and a probe.
3. I deploy from my computer, because GitHub has no access to the lab:

   ```sh
   make site ENV=prod SITE_OPTIONS="--check --diff"
   make site ENV=prod
   ```

   [site.yml](ansible/playbooks/site.yml) first compares the inventory with the
   Terraform state. BIND, NGINX and Prometheus files are checked before they
   replace the old ones. After the change Ansible queries every DNS record and
   requests every site.
4. A second run should report `changed=0`. From then on Prometheus probes the
   service every 30 seconds. Two minutes of failures send an alert to Telegram.

To go back, remove the entry and run `make site` again. The DNS record, the site
and the probe disappear. Installed packages stay.

## How it is tested

| When | What | Command |
|---|---|---|
| Every pull request | Linters, Terraform tests with a mocked provider, rendered BIND and NGINX templates, unit tests of the alert rules | `make check` |
| Every pull request | Secrets in the Git history, insecure Terraform and Kubernetes settings | `make secrets-scan`, `make misconfig-scan` |
| When a role changes | BIND, NGINX, PostgreSQL and Prometheus roles in [Rocky Linux containers](ansible/molecule/README.md) | `make molecule` |
| Every deployment | The services answer as expected, checked by the roles | `make site` |

What I checked on the running VMs:

- A second Terraform plan showed no changes, and a second Ansible run reported
  `changed=0`.
- A name outside the list gets 404 or a refused TLS connection. A forged
  `X-Forwarded-For` header is replaced before it reaches the backend.
- A Certbot renewal dry run worked and reloaded NGINX. The first real renewal
  is still ahead.
- A test alert reached Telegram.
- All five VMs send logs. I sent a request with made-up secrets and found
  none of them in Loki.
- The first scheduled backup of the database VM and the first scheduled dump
  finished without errors. I restored a dump of 50,000 made-up rows and the
  data matched.

## Repository layout

```
terraform/
  modules/proxmox-vm/      one VM cloned from a cloud-init template
  environments/{lab,prod}/ separate state, variables and plans
  environments/aws*/       a Route 53 test zone with GitHub OIDC, not deployed yet
ansible/
  inventories/{lab,prod}/  example inventories
  playbooks/site.yml       which roles run on which hosts
  roles/                   one role per service, each with a README
  molecule/                role tests in containers
kubernetes/                Envelopr, Traefik and the staging Argo CD example
scripts/                   Extra Prometheus metrics for the Proxmox host
tests/                     offline tests and restore scripts
docs/                      overviews, runbooks and the roadmap
```

## Try it

The checks need no Proxmox and no passwords. Install Terraform >= 1.9, Ansible
core >= 2.18, ansible-lint, yamllint, TFLint, GNU Make, `dig`, and promtool or
Docker. Then run:

```sh
make deps
make check
```

`make help` lists the other commands. `ENV=lab` is the default, so production
always needs `ENV=prod`. To create a real VM, follow
[Provision a VM](docs/runbooks/provision-vm.md). Other
[runbooks](docs/runbooks/README.md) cover restores and an incident drill.

## License

MIT
