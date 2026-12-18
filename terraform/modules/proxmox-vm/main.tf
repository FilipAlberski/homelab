resource "proxmox_virtual_environment_vm" "this" {
  name          = var.name
  description   = "Managed by Terraform (homelab repository). Configured by Ansible."
  node_name     = var.node_name
  vm_id         = var.vm_id
  tags          = sort(distinct(concat(["terraform"], var.tags)))
  on_boot       = true
  started       = true
  scsi_hardware = "virtio-scsi-single"

  agent {
    enabled = true
    trim    = true
    timeout = "60s"
  }

  clone {
    vm_id        = var.template_id
    full         = true
    datastore_id = var.disks[0].datastore_id
  }

  cpu {
    cores = var.cpu_cores
    type  = "host"
  }

  memory {
    dedicated = var.memory_mb
    floating  = var.memory_floating_mb
  }

  dynamic "disk" {
    for_each = var.disks

    content {
      datastore_id = disk.value.datastore_id
      interface    = disk.value.interface
      size         = disk.value.size_gb
      backup       = disk.value.backup
      discard      = "on"
      file_format  = "raw"
      iothread     = true
      ssd          = true
    }
  }

  network_device {
    bridge  = var.network_bridge
    model   = "virtio"
    vlan_id = var.vlan_id
  }

  operating_system {
    type = "l26"
  }

  initialization {
    datastore_id = var.disks[0].datastore_id
    interface    = "ide2"
    upgrade      = false

    user_account {
      username = var.admin_user
      keys     = var.ssh_public_keys
    }

    dns {
      servers = var.dns_servers
      domain  = var.search_domain
    }

    ip_config {
      ipv4 {
        address = var.ip_address
        gateway = var.gateway
      }
    }
  }

  lifecycle {
    # cloud-init is first-boot bootstrap only. After creation, Ansible owns the
    # guest configuration, so Terraform must not rewrite it or the power state.
    ignore_changes = [clone, initialization, started]
  }
}
