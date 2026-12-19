# common

Baseline for every managed host (Rocky Linux / RHEL 10): waits for cloud-init, sets the
timezone, installs chrony, firewalld and the QEMU guest agent, enables automatic
**security-only** updates, and hardens SSH (keys only, no root login, explicit
`AllowUsers`). The SSH drop-in is validated with `sshd -t` before installation.
Keep an existing session open until a new SSH login succeeds.

| Variable | Default | Purpose |
|---|---|---|
| `timezone` | from inventory | System timezone |
| `admin_users` | from inventory | Users allowed to log in over SSH |
| `common_packages` | see defaults | Baseline packages |
| `common_dnf_automatic_upgrade_type` | `security` | `security` or `default` |
| `common_kdump_enabled` | `null` | `true` or `false` manages kdump; `null` leaves it alone |
