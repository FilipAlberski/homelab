module "vm" {
  source   = "../../modules/proxmox-vm"
  for_each = var.vms

  name               = each.key
  vm_id              = each.value.vm_id
  node_name          = var.node_name
  template_id        = var.template_id
  cpu_cores          = each.value.cpu_cores
  memory_mb          = each.value.memory_mb
  memory_floating_mb = each.value.memory_floating_mb
  disks              = each.value.disks
  network_bridge     = var.network.bridge
  vlan_id            = var.network.vlan_id
  ip_address         = "${cidrhost(var.network.cidr, each.value.host_number)}/${split("/", var.network.cidr)[1]}"
  gateway            = var.network.gateway
  dns_servers        = var.network.dns_servers
  search_domain      = var.network.domain
  ssh_public_keys    = var.ssh_public_keys
  tags               = concat(["prod"], each.value.tags)
}
