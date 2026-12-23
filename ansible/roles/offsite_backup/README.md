# offsite_backup

Sends encrypted copies to an S3 bucket in another place, every day at 07:15.
restic encrypts the data on this host, so the storage sees only encrypted files.

- **Database:** the host logs in to the database server as `dump-reader`. Its
  key can run one command there, which prints the daily dumps.
- **Files:** another computer can send one tar archive. Its key can only send,
  not read. Turn it on with `offsite_backup_sender_key`.

It keeps 7 daily, 4 weekly and 6 monthly copies. Once a week it reads a quarter
of the data back. The alerts are in
`roles/prometheus/files/rules/offsite-backup.yml`.

## Setup

1. Create a private bucket that keeps old versions for 30 days.
2. Create a key for this bucket without the right to delete files. A stolen key
   can then hide the copies, but not destroy them during these 30 days.
3. Save the key in 1Password with the fields `username`, `password`, `bucket`
   and `endpoint`. Save a long random password for restic in a second item.
   **Without this password the copies cannot be opened.**
4. Set `offsite_backup_enabled`, `offsite_backup_key_item` and
   `offsite_backup_password_ref` in the private inventory, then run:

```sh
make site ENV=prod                          # stops and asks for the credentials
make offsite-secret ENV=prod HOST=mgmt-01
ssh ansible@<mgmt-ip> sudo -u offsite offsite-restic init   # once
make site ENV=prod
```

## Restore

On the management host:

```sh
sudo -u offsite offsite-restic snapshots
sudo -u offsite offsite-restic dump --tag database latest /postgresql-dumps.tar > dumps.tar
```

Then follow [Restore PostgreSQL](../../../docs/runbooks/restore-postgresql.md).
If this host is gone too, install restic on any computer and set the same
variables as in `/etc/offsite-backup/env`, with the values from 1Password.
