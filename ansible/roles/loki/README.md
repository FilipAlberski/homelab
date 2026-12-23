# loki

Installs Loki as one process that keeps logs on the local disk. They are
deleted after `loki_retention`, 30 days by default. Loki has no size limit, so
watch the disk of this host.

Loki has no login and uses plain HTTP. firewalld accepts only
`loki_clients`, which this repo fills with every managed host. Any of them can
therefore read all logs, send lines under the name of another host, and ask
Loki to shut down. systemd starts it again. Deleting over HTTP is turned off.

Add a host to the `logging` group and run `make site` without `--limit`. That
installs Loki here, Alloy on every host, and the data source and the **Logs**
dashboard in Grafana. Without this group nothing changes.

When a host leaves or gets a new address, remove the old rule by hand:
`firewall-cmd --list-rich-rules` shows it.
