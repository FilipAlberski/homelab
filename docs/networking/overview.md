# Network

- One flat home LAN (`/24`) behind the ISP router. The router cannot hand out a
  custom DNS server, so local names are served by a dedicated DNS VM and reached by
  clients that are configured for it, or through the VPN's split DNS.
- VMs get **static addresses from cloud-init**, never DHCP. In Terraform the last
  octet equals the VM's `host_number`, so an address can be read from the VM map.
- The Proxmox bridge `vmbr0` is untagged today; the VM module already accepts a
  `vlan_id` for a later segmentation step.
- Remote access is through a WireGuard-based VPN with a subnet route; no service
  of the lab is exposed by port forwarding. Public websites use outbound tunnels.

Planned: a separate VLAN for CI runners and test workloads, so that jobs cannot
reach home devices.
