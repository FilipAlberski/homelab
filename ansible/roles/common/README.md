# common

Baseline for every lab host (Rocky Linux / RHEL 10): waits for cloud-init, sets the
timezone, installs chrony, firewalld and the QEMU guest agent, enables automatic
**security-only** updates, and hardens SSH (keys only, no root login, explicit
`AllowUsers`). The SSH drop-in is validated with `sshd -t` before it is installed,
so a bad template cannot lock the operator out.

| Variable | Default | Purpose |
|---|---|---|
| `timezone` | from inventory | System timezone |
| `admin_users` | from inventory | Users allowed to log in over SSH |
| `common_packages` | see defaults | Baseline packages |
| `common_dnf_automatic_upgrade_type` | `security` | `security` or `default` |
