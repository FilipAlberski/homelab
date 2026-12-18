# proxmox-vm

Creates one VM on Proxmox VE by cloning a cloud-init template (bpg/proxmox provider).

- cloud-init sets only the admin user, SSH keys, static IPv4 and DNS on first boot.
  Everything inside the guest after that is Ansible's job, so those fields are ignored
  on later plans.
- Disks are raw, thin, with discard, IO thread and SSD emulation. `backup = false`
  excludes a disk from vzdump (for example a large media disk).
- Ballooning is off by default; databases do not cope well with memory taken away.

```hcl
module "vm" {
  source          = "../../modules/proxmox-vm"
  name            = "app-01"
  vm_id           = 201
  node_name       = "pve"
  template_id     = 9000
  cpu_cores       = 2
  memory_mb       = 4096
  disks           = [{ datastore_id = "local-lvm", interface = "scsi0", size_gb = 32 }]
  ip_address      = "192.0.2.201/24"
  gateway         = "192.0.2.1"
  dns_servers     = ["192.0.2.1"]
  ssh_public_keys = [file("~/.ssh/id_ed25519.pub")]
  tags            = ["apps"]
}
```
