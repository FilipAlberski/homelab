# Roadmap

Status values: **planned**, **in progress**, **done** (verified on real
infrastructure), **code only** (written and checked offline, not applied).

| # | Step | Status |
|---|---|---|
| 0 | Clean repository: Terraform module and lab environment, Ansible baseline, offline checks | code only |
| 1 | CI for this repository (fmt, validate, syntax, lint) on every merge request | planned |
| 2 | CI runner VM, isolated from home devices, registered to GitLab.com | planned |
| 3 | Delivery pipeline for one application: tests, image, scan, SBOM, release by digest | planned |
| 4 | Kubernetes cluster (kubeadm) on NVMe-backed VMs, rebuilt from this repository | planned |
| 5 | GitOps with Argo CD: DEV and STAGING, promotion by digest, rollback | planned |
| 6 | Monitoring: Prometheus, Grafana, Alertmanager, rules tested with promtool | planned |
| 7 | Backups: etcd and database exports off the host, restore drills | planned |
| 8 | Security: SOPS, image signing, admission policy in audit mode | planned |

## Log

### 2026-12-19 — step 0

Repository created. `make check` passes: `terraform fmt`, `terraform validate` in an
isolated copy without a backend, `ansible-playbook --syntax-check` against the
example inventory. `make apply` refusing a stale or missing plan was tested. No
infrastructure was changed from this repository.
