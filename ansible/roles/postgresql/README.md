# postgresql

Installs PostgreSQL 18 from the Rocky Linux repository. Each entry in
`postgresql_databases` creates a database, a user with the same name and the
access rules for its clients:

```yaml
postgresql_data_device: /dev/disk/by-id/scsi-0QEMU_QEMU_HARDDISK_drive-scsi1
postgresql_databases:
  - name: app
    clients: [192.0.2.50]
    password_ref: op://homelab/db-01-app/password
```

A user can reach only its own database, over TLS and with a password. Other
addresses are blocked by both firewalld and `pg_hba.conf`. New users have no
password, so they cannot log in until you copy it from 1Password:

```sh
make site ENV=prod SITE_OPTIONS="--limit db-01"
make db-secret ENV=prod HOST=db-01
```

The server certificate is self-signed. Copy `/var/lib/pgsql/tls/server.crt` to
the client and connect with `sslmode=verify-full` and `sslrootcert`.

Removing an entry does not delete the database, its user or the firewall rule.

## Dumps

A timer dumps every database and the roles at 06:30 to `/var/lib/pgsql/backups`
and keeps 14 days. Copies on the same VM do not replace the backup of the whole
VM. Run a dump now, then restore it into a new database to test it:

```sh
sudo systemctl start postgresql-dump
sudo -iu postgres
createdb restore_test
pg_restore --exit-on-error --no-owner --dbname=restore_test backups/<file>.dump
dropdb restore_test
```

## Administration


```sh
sudo -u postgres psql
```
