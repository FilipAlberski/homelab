# alloy

Installs Grafana Alloy, which sends the systemd journal of the host to Loki.
It runs as the `alloy` user. Its package adds that user to `systemd-journal`,
which is enough to read the journal.

NGINX sends a copy of its logs to the journal, so Alloy needs no access to
`/var/log/nginx`. These are the only fields in an access line:

```json
{"client":"192.0.2.10","method":"GET","host":"app.example.com","path":"/login","status":200,"bytes":512,"seconds":0.012,"upstream_status":"200"}
```

There is no query string, referrer, user agent, cookie, other header or body.
The path is sent as it is, so applications must not put secrets in it. Alloy
removes query strings, referrers and header contents from error lines. The
local journal and `/var/log/nginx` still have them.

The labels are `host`, `unit`, `level` and `job`. Session numbers and user IDs
are cut from unit names to keep the number of streams low. `identifier` is
stored next to each line and can be searched, too.

## Queries

Use them in Grafana under Explore, or open the **Logs** dashboard.

```logql
{host="dns-01", level=~"emerg|alert|crit|error"}
{unit="nginx.service"} | identifier="nginx_error"
{unit="nginx.service"} | identifier="nginx_access" | json | status >= 500
{unit="sshd.service"} |= "Accepted"
```

PostgreSQL writes its own log files in `/var/lib/pgsql/data/log` on `db-01`, so
SQL errors are not in Loki.

## When Loki is down

Alloy keeps trying and sends the missing lines later. Lines that wait in memory
are lost if Alloy restarts before Loki is back.

```sh
systemctl status alloy
journalctl -u alloy -n 50
```
