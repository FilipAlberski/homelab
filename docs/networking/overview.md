# Network

- VPN clients reach local names through split DNS on the existing resolver.
  VMs use the router and a public resolver. Ansible queries the new BIND9
  server directly during the migration.
- VMs get **static addresses from cloud-init**, never DHCP. In Terraform the last
  octet equals the VM's `host_number`, so an address can be read from the VM map.
- The Proxmox bridge `vmbr0` is untagged today; the VM module already accepts a
  `vlan_id` for a later segmentation step.
- Remote access is through a WireGuard-based VPN with a subnet route; no service
  of the lab is exposed by port forwarding. Public websites use outbound tunnels.

Planned: a separate VLAN for CI runners and test workloads, so that jobs cannot
reach home devices.
