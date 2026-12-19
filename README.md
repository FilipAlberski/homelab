# homelab

Terraform provisions Rocky Linux VMs on a single Proxmox node. Ansible
configures the guests and runs DNS checks from the control machine.

**One production VM** serves an internal zone with BIND9.
The existing resolver still handles client traffic while I test the new
server directly. NGINX follows the DNS migration on the [roadmap](docs/roadmap.md).

## What I verified

- A second Terraform plan showed no changes after the VM was created.
- Two consecutive Ansible runs reported `changed=0`.
- BIND9 returned the expected local A records and NXDOMAIN for a missing
  name. External lookups also worked after a cache flush.
- SSH accepted the automation key and rejected direct root login.

## Architecture

```mermaid
flowchart LR
  TF[Terraform] -->|API| PVE[Proxmox]
  PVE -->|Clone cloud-init template| VM[Rocky Linux VM]
  AN[Ansible] -->|SSH| VM
  VM --> DNS[BIND9]
  TEST[Controller] -->|Direct DNS queries| DNS
  CLIENT[Network clients] --> OLD[Existing resolver]
```

See the [host layout](docs/architecture/overview.md) and
[network](docs/networking/overview.md).

## Repository layout

```
terraform/
  modules/proxmox-vm/      one VM cloned from a cloud-init template
  environments/{lab,prod}/ separate state, VM maps and plans
ansible/
  inventories/{lab,prod}/  separate example inventories
  playbooks/site.yml       baseline for every host, then BIND9 on the dns group
  roles/common/            timezone, chrony, firewalld, security updates, SSH hardening
  roles/bind/              BIND9 with one internal zone, checked before every reload
docs/
  architecture/  networking/  runbooks/  roadmap.md
```

## Getting started

Use Terraform >= 1.9, Ansible core >= 2.18, GNU Make and `dig`.
Run `make deps` and `make check` to validate both environments without
access to Proxmox. Provider and collection downloads may need Internet access.

`ENV=lab` is the default. Use `ENV=prod` explicitly for production.
Each has its own local state, saved plan, variables and Ansible inventory.
Keep VMIDs and IPs unique across environments. Existing hand-managed VMs
stay outside both inventories.

See [Provision a VM](docs/runbooks/provision-vm.md) for the deployment steps
and [console access](ansible/roles/common/README.md#console-passwords) for
optional password management with 1Password.

## License

MIT
