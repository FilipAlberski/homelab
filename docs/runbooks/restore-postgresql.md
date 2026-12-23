# Restore PostgreSQL

The database server dumps every database and the roles each day, see the
[postgresql role](../../ansible/roles/postgresql/README.md#dumps). `app` is the
example database. `roles-*.sql` contains password hashes, so keep it private.

## Test a dump

1. Make a dump and describe the source right after it. Rows written in between
   show up as differences, so pick a quiet moment. Run this on your computer:

   ```sh
   ssh ansible@<db-ip> 'sudo systemctl start postgresql-dump'
   ssh ansible@<db-ip> 'sudo -iu postgres psql -XqAt app' < tests/compare-postgresql.sql > source.txt
   ```

2. On the server, check free space and read the whole dump. `pg_restore --list`
   is not enough, because it accepts a truncated file.

   ```sh
   sudo -iu postgres
   df -h ~
   ls -lt backups | head
   pg_restore --file=/dev/null backups/<file>.dump && echo readable
   ```

3. Restore into a new database and note the time.

   ```sh
   createdb --owner=app restore_test
   time pg_restore --exit-on-error --dbname=restore_test backups/<file>.dump
   ```

4. Describe the copy from your computer. No output from `diff` means the same
   rows, sequences, owners and grants.

   ```sh
   ssh ansible@<db-ip> 'sudo -iu postgres psql -XqAt restore_test' < tests/compare-postgresql.sql > restored.txt
   diff source.txt restored.txt
   ```

5. Run `dropdb restore_test` as `postgres`. If it stays, the next daily dump
   includes it.

## Rebuild the server

The dumps are on the same VM as the database. If the whole VM is lost, first try
to [restore the VM](restore-vm.md). Rebuild it only if that fails and you
have a copy of the dumps from another place.

1. Create the VM and run `make site` for it. This creates the empty databases,
   their users and the access rules. Keep the applications stopped.
2. Copy one `roles-*.sql` and the dumps with the same time to
   `/var/lib/pgsql/backups`, owned by `postgres` with mode `0600`.
3. As `postgres`, load the roles, then each database. The only errors expected
   from the first command are `role "..." already exists`.

   ```sh
   psql -X -d postgres -f backups/roles-<time>.sql
   pg_restore --exit-on-error --dbname=app backups/app-<time>.dump
   ```

4. Passwords come back with the roles. The server certificate is new, so copy
   `/var/lib/pgsql/tls/server.crt` to the clients again.
5. Run `make site` again, check the row counts and log in as the application
   before you start it.
