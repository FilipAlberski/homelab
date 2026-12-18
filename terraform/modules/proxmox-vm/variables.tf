variable "name" {
  description = "VM name, also used as the guest hostname."
  type        = string

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,30}[a-z0-9]$", var.name))
    error_message = "Use 3-32 lowercase letters, digits and hyphens, starting with a letter."
  }
}

variable "vm_id" {
  description = "Unique Proxmox VMID."
  type        = number

  validation {
    condition     = var.vm_id >= 100 && var.vm_id < 1000000
    error_message = "VMID must be between 100 and 999999."
  }
}

variable "node_name" {
  description = "Proxmox node that hosts the VM."
  type        = string
}

variable "template_id" {
  description = "VMID of the cloud-init enabled template to clone."
  type        = number
}

variable "cpu_cores" {
  description = "Number of vCPU cores."
  type        = number
  default     = 2

  validation {
    condition     = var.cpu_cores >= 1 && var.cpu_cores <= 16
    error_message = "cpu_cores must be between 1 and 16."
  }
}

variable "memory_mb" {
  description = "Memory in MiB."
  type        = number
  default     = 2048

  validation {
    condition     = var.memory_mb >= 512
    error_message = "memory_mb must be at least 512."
  }
}

variable "memory_floating_mb" {
  description = "Balloon minimum in MiB. 0 disables ballooning (recommended for databases)."
  type        = number
  default     = 0

  validation {
    condition     = var.memory_floating_mb >= 0 && var.memory_floating_mb <= var.memory_mb
    error_message = "memory_floating_mb must be between 0 and memory_mb."
  }
}

variable "disks" {
  description = "Disks attached to the VM. The first one is the system disk cloned from the template."
  type = list(object({
    datastore_id = string
    interface    = string
    size_gb      = number
    backup       = optional(bool, true)
  }))

  validation {
    condition     = length(var.disks) >= 1 && var.disks[0].size_gb >= 20
    error_message = "At least one system disk of 20 GiB or more is required."
  }

  validation {
    condition     = length(distinct([for d in var.disks : d.interface])) == length(var.disks)
    error_message = "Disk interfaces must be unique."
  }
}

variable "network_bridge" {
  description = "Proxmox bridge for the VM network interface."
  type        = string
  default     = "vmbr0"
}

variable "vlan_id" {
  description = "Optional VLAN tag. null means untagged."
  type        = number
  default     = null
}

variable "ip_address" {
  description = "Static IPv4 address with prefix, e.g. 192.0.2.10/24."
  type        = string

  validation {
    condition     = can(cidrhost(var.ip_address, 0))
    error_message = "ip_address must be an IPv4 address in CIDR notation."
  }
}

variable "gateway" {
  description = "Default IPv4 gateway."
  type        = string
}

variable "dns_servers" {
  description = "DNS servers written by cloud-init."
  type        = list(string)
}

variable "search_domain" {
  description = "DNS search domain written by cloud-init."
  type        = string
  default     = null
}

variable "admin_user" {
  description = "Initial administrative user created by cloud-init."
  type        = string
  default     = "ansible"
}

variable "ssh_public_keys" {
  description = "Public SSH keys authorised for admin_user."
  type        = list(string)

  validation {
    condition     = length(var.ssh_public_keys) > 0
    error_message = "At least one SSH public key is required."
  }
}

variable "tags" {
  description = "Proxmox tags. 'terraform' is always added."
  type        = list(string)
  default     = []
}
