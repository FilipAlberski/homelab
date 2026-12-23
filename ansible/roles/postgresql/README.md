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
VM. Run a dump now with `sudo systemctl start postgresql-dump`. To test one or to
rebuild the server, see [Restore PostgreSQL](../../../docs/runbooks/restore-postgresql.md).

## Metrics

`postgresql_metrics_enabled: true` publishes two sets of metrics for
Prometheus. Set it for the `database` group:

- After every dump, `postgresql-dump-metrics` writes the result, time and size
  of the newest good dumps. `node_exporter` reads the file. A failed dump keeps
  the old times.
- `postgres_exporter` listens on port 9187. Only the monitoring server can reach
  it. It logs in through the local socket without a password and can read
  statistics, but not the tables of the applications.

Then add the `postgresql` job to `monitoring_scrape_configs`, as in the
example inventory. The metrics of the dump appear after the first run:

```sh
sudo systemctl start postgresql-dump
curl -s http://127.0.0.1:9100/metrics | grep ^postgresql_dump
curl -s http://127.0.0.1:9187/metrics | grep ^pg_up
```

The alerts are in `roles/prometheus/files/rules/database-backup.yml`.
Setting the variable back to `false` does not stop the exporter or remove its
firewall rule.

## Administration


```sh
sudo -u postgres psql
```
