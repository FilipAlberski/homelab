# prometheus

Installs Prometheus from EPEL and scrapes `node_exporter` on every host in the
inventory. The configuration is checked with `promtool` before it replaces the
old file. Data is kept for 30 days or up to 20 GB.

Prometheus has no login here, so it listens only on `127.0.0.1`. Open it
through an SSH tunnel and go to <http://localhost:9090/targets>:

```sh
ssh -N -L 9090:127.0.0.1:9090 ansible@<monitoring-ip>
```

A new host appears after `make site` runs for that host and for the monitoring
server.

Alert rules are in `files/rules/`. Every file there is checked with `promtool`
and loaded, and firing alerts are listed at <http://localhost:9090/alerts>. The
[alertmanager](../alertmanager/README.md) role sends them to Telegram. Unit
tests for the rules are in `tests/prometheus/*_test.yml`:

```sh
make prometheus-test   # uses promtool, or Docker when it is not installed
```

A dead VM gives one message, `HostDown`. Alertmanager mutes the other alerts of
the same host, and alerts of services when the proxy is down.

To scrape something other than hosts, add entries to
`prometheus_extra_scrape_configs`.
