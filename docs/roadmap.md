# Roadmap

The production DNS, proxy and monitoring VMs are running. VPN clients use the new DNS
server. The first existing service now runs behind NGINX.

| Step | Status |
|---|---|
| Provision the production VM with Terraform and apply the Ansible baseline | Done |
| Deploy BIND9 and test local records, negative answers and recursion | Done |
| Add the DNS and proxy VMs to scheduled backups and verify a recovery | Backups added, restore test planned |
| Compare both resolvers and move VPN clients to the new DNS server | Done |
| Route a sample service through NGINX and reject unknown hostnames | Done |
| Serve a test name over HTTPS with automatic renewal | Done |
| Move existing services behind NGINX | In progress |
| Create the DNS record and the proxy site from one service entry | Done |
| Run Terraform and Ansible checks on pull requests | Done |
| Run the main roles in containers and scan pull requests | Done |
| Provision an isolated CI runner | Planned |
| Build, scan and release one application by image digest | Planned |
| Collect host metrics with Prometheus | Done |
| Show host metrics in Grafana behind NGINX | Done |
| Collect logs with Loki and Alloy | Code ready, not deployed |
| Add alerts and a recovery drill | Code ready, not deployed |
| Deploy a PostgreSQL server with per-application access | Done |
| Dump the databases every day and test a restore | Done |
| Move the first application to the PostgreSQL server | Planned |
| Write and test staging manifests for Traefik and Argo CD in a local cluster | Done |
| Deploy staging with Kubernetes and Argo CD | Planned |
| Restore database and etcd backups from off-host storage | Planned |
| Test SOPS, image signing and admission policies in audit mode | Planned |
| Test a scoped AWS integration | Code ready, not deployed |

## DNS cutover

Check the existing resolver for local zones, aliases, split DNS and filtering
rules. Compare answers for each required name from a client on each network:

```sh
tests/compare-dns.sh OLD_IP NEW_IP < names.txt
```

Test the application by hostname, including HTTPS. Keep the previous resolver
running until the new one has been stable, and point the split DNS back to it
if a check fails.
