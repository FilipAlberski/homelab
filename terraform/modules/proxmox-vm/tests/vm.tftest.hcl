# Runs without Proxmox: the provider is mocked. Start it with `make tf-test`.
# Each bad input breaks one rule only, so a removed rule fails its own test.
mock_provider "proxmox" {}

variables {
  name            = "db-01"
  vm_id           = 232
  node_name       = "pve"
  template_id     = 9000
  cpu_cores       = 2
  memory_mb       = 4096
  ip_address      = "192.0.2.232/24"
  gateway         = "192.0.2.1"
  dns_servers     = ["192.0.2.1"]
  ssh_public_keys = ["ssh-ed25519 AAAA test"]
  tags            = ["prod", "database", "prod"]
  disks = [
    { datastore_id = "local-lvm", interface = "scsi0", size_gb = 20 },
    { datastore_id = "local-lvm", interface = "scsi1", size_gb = 40, backup = false },
  ]
}

run "create_vm_with_data_disk" {
  assert {
    condition     = output.vm_id == 232 && output.name == "db-01" && output.ipv4_address == "192.0.2.232"
    error_message = "Outputs must show the VMID, name and address without the prefix."
  }

  assert {
    condition = jsonencode([for d in proxmox_virtual_environment_vm.this.disk : [d.interface, d.size, d.backup]]) == jsonencode([
      ["scsi0", 20, true],
      ["scsi1", 40, false],
    ])
    error_message = "The data disk must follow the system disk, and backup must default to true."
  }

  assert {
    condition     = join(",", proxmox_virtual_environment_vm.this.tags) == "database,prod,terraform"
    error_message = "Tags must be sorted, unique and include terraform."
  }

  assert {
    condition     = proxmox_virtual_environment_vm.this.memory[0].floating == 0
    error_message = "Ballooning must be off by default."
  }
}

# This run and the next one plan against the VM created above.
run "ignore_first_boot_settings" {
  command = plan

  variables {
    template_id     = 9001
    ssh_public_keys = ["ssh-ed25519 BBBB other"]
    dns_servers     = ["192.0.2.53"]
  }

  assert {
    condition     = proxmox_virtual_environment_vm.this.clone[0].vm_id == 9000
    error_message = "A new template must not change an existing VM."
  }

  assert {
    condition = (
      proxmox_virtual_environment_vm.this.initialization[0].user_account[0].keys[0] == "ssh-ed25519 AAAA test" &&
      proxmox_virtual_environment_vm.this.initialization[0].dns[0].servers[0] == "192.0.2.1"
    )
    error_message = "New cloud-init settings must not change an existing VM."
  }
}

run "resize_existing_vm" {
  command = plan

  variables {
    cpu_cores = 4
  }

  assert {
    condition     = proxmox_virtual_environment_vm.this.cpu[0].cores == 4
    error_message = "CPU changes must still reach an existing VM."
  }
}

run "one_disk_is_enough" {
  command = plan

  variables {
    disks = [{ datastore_id = "local-lvm", interface = "scsi0", size_gb = 20 }]
  }

  assert {
    condition     = length(proxmox_virtual_environment_vm.this.disk) == 1
    error_message = "The data disk must stay optional."
  }
}

run "reject_name" {
  command = plan
  variables {
    name = "DB_01"
  }
  expect_failures = [var.name]
}

run "reject_vm_id_too_low" {
  command = plan
  variables {
    vm_id = 99
  }
  expect_failures = [var.vm_id]
}

run "reject_vm_id_too_high" {
  command = plan
  variables {
    vm_id = 1000000
  }
  expect_failures = [var.vm_id]
}

run "reject_zero_cores" {
  command = plan
  variables {
    cpu_cores = 0
  }
  expect_failures = [var.cpu_cores]
}

run "reject_too_many_cores" {
  command = plan
  variables {
    cpu_cores = 17
  }
  expect_failures = [var.cpu_cores]
}

run "reject_low_memory" {
  command = plan
  variables {
    memory_mb = 511
  }
  expect_failures = [var.memory_mb]
}

run "reject_negative_balloon" {
  command = plan
  variables {
    memory_floating_mb = -1
  }
  expect_failures = [var.memory_floating_mb]
}

run "reject_balloon_above_memory" {
  command = plan
  variables {
    memory_floating_mb = 4097
  }
  expect_failures = [var.memory_floating_mb]
}

run "reject_empty_disk_list" {
  command = plan
  variables {
    disks = []
  }
  expect_failures = [var.disks]
}

run "reject_small_system_disk" {
  command = plan
  variables {
    disks = [{ datastore_id = "local-lvm", interface = "scsi0", size_gb = 19 }]
  }
  expect_failures = [var.disks]
}

run "reject_duplicate_disk_interface" {
  command = plan
  variables {
    disks = [
      { datastore_id = "local-lvm", interface = "scsi0", size_gb = 20 },
      { datastore_id = "local-lvm", interface = "scsi0", size_gb = 40 },
    ]
  }
  expect_failures = [var.disks]
}

run "reject_address_without_prefix" {
  command = plan
  variables {
    ip_address = "192.0.2.232"
  }
  expect_failures = [var.ip_address]
}

run "reject_missing_ssh_key" {
  command = plan
  variables {
    ssh_public_keys = []
  }
  expect_failures = [var.ssh_public_keys]
}
