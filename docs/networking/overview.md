# Network

- VPN clients send queries for local names to BIND9 on `dns-01` (split DNS). The
  VMs themselves use the router and a public resolver.
- VMs get static addresses from cloud-init, never DHCP. The last octet equals
  the `host_number` in the Terraform VM map.
- No port is forwarded from the Internet. I connect over a WireGuard-based VPN.
  Public websites on an older VM use outbound tunnels.
- Everything is in one untagged network today. firewalld on each VM limits who
  can connect:

| Port | Open to |
|---|---|
| 22 (SSH) | Everyone in the network, but only with a key |
| 53 on `dns-01` | Everyone, but BIND answers only the networks in `bind_clients` |
| 80 and 443 on `proxy-01` | Everyone in the network |
| 3000 (Grafana) | `proxy-01` |
| 9100 (host metrics), 9187 (PostgreSQL metrics) | `monitoring-01` |
| 3100 (Loki) | Managed VMs |
| 5432 on `db-01` | Listed clients only, including both Kubernetes workers over TLS |
| 6443 on `k8s-cp-01` (Kubernetes API) | Cluster nodes and `kubeadm_api_clients` |
| 30000-32767 on cluster nodes (NodePorts) | `proxy-01` |

Prometheus, Alertmanager and blackbox_exporter listen only on `127.0.0.1`.
Pods use `10.244.0.0/16` and Services `10.96.0.0/16`.

Planned: a separate VLAN for test workloads, so that they cannot reach home
devices. The VM module already accepts a `vlan_id`.

## Changing the DNS server

Compare both servers before moving any client, for each name in use:

```sh
tests/compare-dns.sh OLD_IP NEW_IP < names.txt
```

Then open the applications by name, including HTTPS. Keep the old server running
until the new one has been stable, and point the split DNS back to it if
something fails.
