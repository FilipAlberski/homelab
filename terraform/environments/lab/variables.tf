variable "node_name" {
  description = "Proxmox node that hosts the lab VMs."
  type        = string
  default     = "pve"
}

variable "template_id" {
  description = "VMID of the cloud-init template used for every VM."
  type        = number
}

variable "network" {
  description = "Lab network settings."
  type = object({
    cidr        = string
    gateway     = string
    dns_servers = list(string)
    bridge      = optional(string, "vmbr0")
    vlan_id     = optional(number)
    domain      = optional(string)
  })

  validation {
    condition     = can(cidrhost(var.network.cidr, 0))
    error_message = "network.cidr must be an IPv4 CIDR block."
  }
}

variable "ssh_public_keys" {
  description = "Public SSH keys for the initial admin user."
  type        = list(string)
}

variable "vms" {
  description = <<-EOT
    VMs managed in this environment, keyed by name. The last octet of each VM's
    address equals its VMID offset (host_number), which keeps IPs predictable.
  EOT
  type = map(object({
    vm_id              = number
    host_number        = number
    cpu_cores          = optional(number, 2)
    memory_mb          = optional(number, 2048)
    memory_floating_mb = optional(number, 0)
    disks = list(object({
      datastore_id = string
      interface    = string
      size_gb      = number
      backup       = optional(bool, true)
    }))
    tags = optional(list(string), [])
  }))
  default = {}

  validation {
    condition     = length(distinct([for v in values(var.vms) : v.vm_id])) == length(var.vms)
    error_message = "Every VM needs a unique vm_id."
  }

  validation {
    condition     = length(distinct([for v in values(var.vms) : v.host_number])) == length(var.vms)
    error_message = "Every VM needs a unique host_number."
  }
}
