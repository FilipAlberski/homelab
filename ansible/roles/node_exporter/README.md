# node_exporter

Installs `node-exporter` from EPEL and exposes host metrics on port 9100.
firewalld accepts connections only from `node_exporter_clients`, which this
repo fills with the hosts of the `monitoring` group.

Each run reads the metrics on the host and checks that the controller cannot
reach the port. The last play in `site.yml` checks that Prometheus sees the
host as `up`.

Other programs can publish metrics as `*.prom` files. Add their directories to
`node_exporter_textfile_dirs`, readable by the `prometheus` user.

When the monitoring server gets a new address, remove the old rule by hand:
`firewall-cmd --list-rich-rules` shows it.
