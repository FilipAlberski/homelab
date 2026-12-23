# grafana

Installs Grafana from the Rocky Linux repository with Prometheus as the data
source and these dashboards:

- **Overview**, the home page: firing alerts, hosts, services, certificates,
  and the age of backups and dumps. Red tiles use the limits of the alert rules.
- **Hosts**: CPU, memory, disk and network of every host.
- **PostgreSQL**: connections, transactions, sizes and dumps.

They come from files, so change them here and not in the browser. A gray "No
data" tile means that nothing collects this metric yet.

Create a Login item named `grafana` in the `homelab` vault with the user
`admin`. The first run installs the package and stops until the password is on
the host:

```sh
make site ENV=prod SITE_OPTIONS="--limit monitoring-01"
make grafana-secret ENV=prod HOST=monitoring-01
make site ENV=prod
```

Grafana uses this password only when it creates its database. To change it
later, update 1Password and set the new password in Grafana as well.

firewalld accepts connections only from the proxy. Add the service to
`web_services` to get its DNS record and HTTPS site:

```yaml
- { name: grafana, upstream: "http://192.0.2.220:3000", tls: true, check_path: /api/health }
```

With a host in the `logging` group, Grafana also gets Loki as a data source and
the **Logs** dashboard.
