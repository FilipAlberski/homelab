# Roadmap

The production DNS VM is running. The lab environment has been checked
locally. Client migration is still pending.

| Step | Status |
|---|---|
| Provision the production VM with Terraform and apply the Ansible baseline | Done |
| Deploy BIND9 and test local records, negative answers and recursion | Done |
| Add the DNS VM to scheduled backups and verify a recovery | Backup done, restore test planned |
| Compare both resolvers and move one test client before wider rollout | Answers match, clients not moved |
| Route a sample service through NGINX and reject unknown hostnames | Planned |
| Run Terraform and Ansible checks on merge requests | Planned |
| Provision an isolated CI runner | Planned |
| Build, scan and release one application by image digest | Planned |
| Add metrics, alerts and a recovery drill | Planned |
| Deploy staging with Kubernetes and Argo CD | Planned |
| Restore database and etcd backups from off-host storage | Planned |
| Test SOPS, image signing and admission policies in audit mode | Planned |
| Test a scoped AWS integration | Planned |

## DNS cutover

Check the existing resolver for local zones, aliases, split DNS and filtering
rules. Compare answers for each required name from a client on each network:

```sh
tests/compare-dns.sh OLD_IP NEW_IP < names.txt
```

Test the application by hostname, including HTTPS. Keep the existing resolver
available and restore the previous client DNS settings if a check fails.
