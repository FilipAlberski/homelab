# blackbox_exporter

Checks from the outside whether the services behind the proxy and the DNS
server answer. The exporter sends the requests and Prometheus collects the
results. It listens only on `127.0.0.1:9115`.

There is no separate list of targets. Every entry in `web_services` is probed
over HTTPS or HTTP, as its `tls` says, on its `check_path`. The monitoring
server cannot resolve these names, because it does not use the BIND server. The
probe goes to `bind_proxy_address` instead and sends the service name in the
Host header and in TLS, so the certificate is checked for that name. The DNS
probe asks the BIND server for `proxy.<bind_zone>` and compares the address.

`alert: false` in an entry keeps the probe but sends no alerts, for example for
staging. The result is `probe_success{instance="<name>"}` in Grafana (Explore).

It is off by default. Turn it on for the `monitoring` group in the private
inventory:

```yaml
blackbox_exporter_enabled: true
```

The monitoring server has to be in `bind_clients`, otherwise BIND refuses the
DNS probe. The alerts are in `roles/prometheus/files/rules/blackbox.yml`.
`TargetDown` for a `blackbox-*` job means that the exporter itself is down.

To see why a probe fails, run it by hand on the monitoring server:

```sh
curl 'http://127.0.0.1:9115/probe?module=http&target=https://<proxy-ip>/&hostname=app.example.com&debug=true'
curl 'http://127.0.0.1:9115/probe?module=dns&target=<dns-ip>:53&debug=true'
```
