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
| `common_root_partition` | empty | LVM partition to grow with the root filesystem, e.g. `/dev/sda3`; empty leaves the disk alone |

## Console passwords

Install the [1Password CLI](https://developer.1password.com/docs/cli/get-started/)
and enable desktop integration. The controller needs Python 3 and OpenSSL with
`passwd -6`. Create two Login items in the `homelab` vault, `ansible` and `root`,
with different passwords. Both environments use the same items by default.
Override the vault with `OP_VAULT`. Each VM uses its own salt.

```sh
op whoami
make console ENV=prod HOST=dns-01 ROOT=1 CHECK=1
make console ENV=prod HOST=dns-01 ROOT=1
```

Omit `ROOT=1` to leave root unchanged. Keep SSH open while testing the
Proxmox console. SSH stays key-only. After a rebuild or password rotation,
rerun the command for each affected VM. Regular `make site` runs skip password management.
