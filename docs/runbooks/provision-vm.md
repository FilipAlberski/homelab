# Provision a VM

**When:** a new VM is needed in the lab environment.
**Changes:** one new VM on Proxmox; nothing else.
**Time:** about 5 minutes.

1. Add an entry to `vms` in `terraform/environments/lab/terraform.tfvars`
   (unique `vm_id` and `host_number`, disks, tags).
2. `make plan ENV=lab` and read the plan: exactly one `module.vm["<name>"]` to add,
   nothing to change or destroy.
3. `make apply ENV=lab`. It refuses to run if a Terraform file changed after step 2.
4. Record the SSH host key out of band and compare it with the Proxmox console:
   ```sh
   ssh-keyscan -t ed25519 <ip> | tee -a ~/.ssh/known_hosts | ssh-keygen -lf -
   ```
5. Add the host to `ansible/inventories/lab/hosts.yml`, then `make site`.

**Verify:** `ssh ansible@<ip>` works with a key, password login is refused,
`systemctl is-active chronyd firewalld qemu-guest-agent` reports three `active`.

**Roll back:** remove the entry from `vms`, `make plan` (exactly one destroy),
`make apply`.
