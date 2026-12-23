# Provision a VM

Choose `lab` for experiments or `prod` for managed services. The examples below
use lab. Keep existing services online until the replacement passes its tests.

1. Check the VMID across the cluster and the static IP against DHCP and existing
   hosts. Use `lab-role-01` in lab and `role-01` in prod. Keep the same name
   in Terraform and Ansible. Check for collisions with existing names first.
2. In the chosen Terraform directory, copy `terraform.tfvars.example` to
   `terraform.tfvars` only if missing. Replace all sample values. Set
   `PROXMOX_VE_ENDPOINT` and `PROXMOX_VE_API_TOKEN` in your shell. For
   1Password, store the complete API token in the password field of a Login
   item and export only its reference. The Makefile runs Terraform through
   `op run` for plan and apply when the value starts with `op://`.

   ```sh
   export PROXMOX_VE_API_TOKEN=op://homelab/proxmox-terraform/password
   ```

3. Run `make init ENV=lab`, then `make plan ENV=lab`. Expect one new VM and
   no changes or deletions. Review the name, template, network and storage.
   After approval, run `make apply ENV=lab`. A repeat plan should be empty.
4. Verify the SSH host key fingerprint against the VM console before trusting it.
   In `ansible/inventories/lab`, create `hosts.yml` from `hosts.example.yml`.
   Use the addresses from `terraform -chdir=terraform/environments/lab output vms`.
   For DNS, set the zone, allowed client networks and planned proxy address.
5. Run `make deps`, then `make site ENV=lab`. The playbook checks the inventory
   against Terraform state before connecting. Repeat for `changed=0`.
   Query the new DNS server directly from a client and compare the answer with
   the intended proxy address before switching any clients.

## Add one VM later

Prometheus and Loki have to learn about the new VM, so include them:

```sh
make site ENV=prod SITE_OPTIONS="--limit app-01,monitoring-01,logging-01"
```

## Build everything from zero

The first runs stop when a secret is missing. That is expected. Each command
copies one secret from 1Password, and the next run continues:

```sh
make acme-secret ENV=prod HOST=proxy-01            # only with certbot_enabled
make site ENV=prod                                 # stops at the Telegram token
make alertmanager-secret ENV=prod HOST=monitoring-01
make site ENV=prod                                 # stops at the Grafana password
make grafana-secret ENV=prod HOST=monitoring-01
make site ENV=prod
```

## Go back

To roll back a cutover, point clients back to the previous server. Keep both
VMs until recovery is verified. For a separately approved removal, delete only
the new VM entry, review a fresh plan for exactly one destroy, then apply it
in the same environment and remove the retired inventory entry.
