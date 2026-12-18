# homelab

Infrastructure as code for a single-node Proxmox homelab, built as a small but
production-minded platform: VMs from Terraform, configuration from Ansible, and
(next) Kubernetes with GitOps, CI/CD and monitoring for one real application.

> **Status: foundation.** This repository was started from scratch on 2026-12-19.
> It does not manage any running VM yet. A few existing services still run on
> hand-maintained VMs outside this repository; they are out of scope until they
> are migrated. See [the roadmap](docs/roadmap.md).

## Goals

- **Reproducible:** every managed VM and its configuration can be rebuilt from this
  repository plus a documented set of secrets.
- **Safe changes:** offline checks on every change, saved Terraform plans that are
  refused once their sources change, SSH host keys verified, no secrets in Git.
- **Honest documentation:** what is running, what is only code, and what failed are
  stated separately.

## Architecture

```mermaid
flowchart TB
  subgraph Operator workstation
    TF[Terraform<br/>environments/lab]
    AN[Ansible<br/>inventories/lab]
  end
  subgraph Proxmox VE node
    TPL[(Cloud-init template)]
    VM1[VM]:::planned
    VM2[VM]:::planned
  end
  TF -- Proxmox API, least-privilege token --> TPL
  TPL -- full clone --> VM1 & VM2
  AN -- SSH, verified host keys --> VM1 & VM2
  classDef planned stroke-dasharray: 4 4
```

Details: [architecture overview](docs/architecture/overview.md) and
[network](docs/networking/overview.md).

## Repository layout

```
terraform/
  modules/proxmox-vm/      one VM cloned from a cloud-init template
  environments/lab/        the lab environment (VM map, network, template)
ansible/
  inventories/lab/         example inventory and non-secret group variables
  playbooks/site.yml       baseline for every host
  roles/common/            timezone, chrony, firewalld, security updates, SSH hardening
docs/
  architecture/  networking/  runbooks/  roadmap.md
```

More top-level directories (`kubernetes/`, `monitoring/`, CI) are added when they get
their first real content, not before.

## Getting started

Requirements: Terraform >= 1.9, Ansible core >= 2.18, GNU Make.

```sh
make help     # list targets
make check    # offline: terraform fmt + validate, ansible syntax check
```

Working against a real Proxmox node:

```sh
export PROXMOX_VE_ENDPOINT=https://<proxmox>:8006/
export PROXMOX_VE_API_TOKEN='<user>@<realm>!<token>=<secret>'
cp terraform/environments/lab/terraform.tfvars.example terraform/environments/lab/terraform.tfvars
make init plan     # review the plan
make apply         # refuses the plan if any Terraform file changed since `make plan`

cp ansible/inventories/lab/hosts.example.yml ansible/inventories/lab/hosts.yml
make deps site
```

Real values (`terraform.tfvars`, `hosts.yml`, state, vault files) are git-ignored.

## License

MIT
