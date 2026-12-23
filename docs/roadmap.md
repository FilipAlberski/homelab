# Roadmap

"Done" means that it runs on the VMs or in GitHub Actions and I checked it.

| Step | Status |
|---|---|
| **DNS and proxy** | |
| Create VMs with Terraform and configure them with one Ansible baseline | Done |
| Run BIND9 and move VPN clients to it | Done |
| Serve HTTPS through NGINX with a certificate that renews itself | Done, first real renewal still ahead |
| Create the DNS record and the proxy site from one service entry | Done |
| Move the first existing application behind NGINX | Done |
| Turn off the old DNS and proxy VMs, kept as a way back | Planned |
| **Tests** | |
| Run Terraform and Ansible checks on pull requests | Done |
| Run the main roles in containers and scan pull requests | Done |
| **Monitoring** | |
| Collect host metrics and show them in Grafana | Done |
| Probe every web service and the DNS server | Done |
| Send alerts to Telegram | Done |
| Collect logs with Loki and Alloy | Done |
| Show the state of the lab on one Grafana page and mute repeated alerts | Done |
| Break a test service and find the cause ([drill](runbooks/incident-drill.md)) | Planned |
| **Data** | |
| Run PostgreSQL with one database and user per application | Done |
| Dump the databases every day and restore a dump with test data | Done |
| Back up the VMs every day | Done for four VMs, first backup of the logging VM still ahead |
| Restore a whole VM on an isolated copy ([runbook](runbooks/restore-vm.md)) | Planned |
| Move the first application to the PostgreSQL server | Done |
| Keep an encrypted copy of the database and my files in another place and restore from it | Done |
| **Next** | |
| Write and test staging manifests for Traefik and Argo CD in a local cluster | Done |
| Build a small Kubernetes cluster with kubeadm | Done |
| Run Envelopr on two workers | Done |
| Test losing one worker | Done, by shutting it down |
| Deploy one application to staging with Argo CD, by image digest | Done, a new version not tried yet |
| Test a small AWS setup | Code ready, not deployed |
| Try SOPS, image signing and admission policies | Planned |

I no longer plan my own CI runner. This repository is public, so a pull
request from a fork could run its code inside my network. GitHub runners do the
checks and have no access to the lab.
