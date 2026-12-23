# Runs without Proxmox: the provider is mocked. Start it with `make tf-test`.
# Each bad input breaks one rule only, so a removed rule fails its own test.
mock_provider "proxmox" {}

variables {
  node_name   = "pve"
  template_id = 9000
  network = {
    cidr        = "192.0.2.0/24"
    gateway     = "192.0.2.1"
    dns_servers = ["192.0.2.1"]
  }
  ssh_public_keys = ["ssh-ed25519 AAAA test"]
}

run "valid_vms" {
  command = plan

  variables {
    vms = {
      dns-01 = {
        vm_id       = 210
        host_number = 210
        disks       = [{ datastore_id = "local-lvm", interface = "scsi0", size_gb = 20 }]
      }
      db-01 = {
        vm_id       = 232
        host_number = 232
        disks = [
          { datastore_id = "local-lvm", interface = "scsi0", size_gb = 20 },
          { datastore_id = "local-lvm", interface = "scsi1", size_gb = 40 },
        ]
      }
    }
  }

  assert {
    condition = jsonencode(output.vms) == jsonencode({
      dns-01 = { vm_id = 210, ipv4 = "192.0.2.210" }
      db-01  = { vm_id = 232, ipv4 = "192.0.2.232" }
    })
    error_message = "Each VM must get its own VMID and the address of its host_number."
  }
}

run "no_vms" {
  command = plan

  variables {
    vms = {}
  }

  assert {
    condition     = length(output.vms) == 0
    error_message = "An empty map must create nothing."
  }
}

run "reject_bad_cidr" {
  command = plan
  variables {
    vms = {}
    network = {
      cidr        = "192.0.2.0"
      gateway     = "192.0.2.1"
      dns_servers = ["192.0.2.1"]
    }
  }
  expect_failures = [var.network]
}

run "reject_lab_name" {
  command = plan
  variables {
    vms = {
      lab-dns-01 = { vm_id = 210, host_number = 210, disks = [{ datastore_id = "local-lvm", interface = "scsi0", size_gb = 20 }] }
    }
  }
  expect_failures = [var.vms]
}

run "reject_legacy_name" {
  command = plan
  variables {
    vms = {
      legacy-dns-01 = { vm_id = 210, host_number = 210, disks = [{ datastore_id = "local-lvm", interface = "scsi0", size_gb = 20 }] }
    }
  }
  expect_failures = [var.vms]
}

run "reject_name_without_number" {
  command = plan
  variables {
    vms = {
      dns = { vm_id = 210, host_number = 210, disks = [{ datastore_id = "local-lvm", interface = "scsi0", size_gb = 20 }] }
    }
  }
  expect_failures = [var.vms]
}

run "reject_network_address" {
  command = plan
  variables {
    vms = {
      dns-01 = { vm_id = 210, host_number = 0, disks = [{ datastore_id = "local-lvm", interface = "scsi0", size_gb = 20 }] }
    }
  }
  expect_failures = [var.vms]
}

run "reject_gateway_address" {
  command = plan
  variables {
    vms = {
      dns-01 = { vm_id = 210, host_number = 1, disks = [{ datastore_id = "local-lvm", interface = "scsi0", size_gb = 20 }] }
    }
  }
  expect_failures = [var.vms]
}

run "reject_broadcast_address" {
  command = plan
  variables {
    vms = {
      dns-01 = { vm_id = 210, host_number = 255, disks = [{ datastore_id = "local-lvm", interface = "scsi0", size_gb = 20 }] }
    }
  }
  expect_failures = [var.vms]
}

run "reject_address_outside_network" {
  command = plan
  variables {
    vms = {
      dns-01 = { vm_id = 210, host_number = 256, disks = [{ datastore_id = "local-lvm", interface = "scsi0", size_gb = 20 }] }
    }
  }
  expect_failures = [var.vms]
}

run "reject_fractional_host_number" {
  command = plan
  variables {
    vms = {
      dns-01 = { vm_id = 210, host_number = 210.5, disks = [{ datastore_id = "local-lvm", interface = "scsi0", size_gb = 20 }] }
    }
  }
  expect_failures = [var.vms]
}

run "reject_duplicate_vm_id" {
  command = plan
  variables {
    vms = {
      dns-01 = { vm_id = 210, host_number = 210, disks = [{ datastore_id = "local-lvm", interface = "scsi0", size_gb = 20 }] }
      db-01  = { vm_id = 210, host_number = 232, disks = [{ datastore_id = "local-lvm", interface = "scsi0", size_gb = 20 }] }
    }
  }
  expect_failures = [var.vms]
}

run "reject_duplicate_host_number" {
  command = plan
  variables {
    vms = {
      dns-01 = { vm_id = 210, host_number = 210, disks = [{ datastore_id = "local-lvm", interface = "scsi0", size_gb = 20 }] }
      db-01  = { vm_id = 232, host_number = 210, disks = [{ datastore_id = "local-lvm", interface = "scsi0", size_gb = 20 }] }
    }
  }
  expect_failures = [var.vms]
}
