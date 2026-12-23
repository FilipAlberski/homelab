# Proxmox metrics

`proxmox-metrics.py` adds what node_exporter does not report on a Proxmox host:
used space of LVM thin pools, SMART health of the disks and the state of each VM.
The alerts are in `ansible/roles/prometheus/files/rules/proxmox.yml`.

The Proxmox host is not managed by Ansible, so install it by hand. It needs
`prometheus-node-exporter` and `smartmontools`:

```sh
scp scripts/proxmox-metrics.py root@<proxmox>:/usr/local/sbin/homelab-proxmox-metrics
scp scripts/homelab-proxmox-metrics.{service,timer} root@<proxmox>:/etc/systemd/system/
ssh root@<proxmox> 'chmod 0755 /usr/local/sbin/homelab-proxmox-metrics &&
  systemctl daemon-reload && systemctl enable --now homelab-proxmox-metrics.timer'
```

Prometheus has to scrape the host with `job_name: proxmox`.
To remove it, disable the timer and delete the three files and
`/var/lib/prometheus/node-exporter/homelab_proxmox.prom`.
