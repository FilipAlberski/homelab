output "vms" {
  description = "Name -> VMID and IPv4 address, for building the Ansible inventory."
  value = {
    for name, vm in module.vm : name => {
      vm_id = vm.vm_id
      ipv4  = vm.ipv4_address
    }
  }
}
