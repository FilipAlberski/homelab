# Incident drill

A simulated failure of a small test service, never of a real application. It
breaks in one of two random ways, and you find out which one.

## Prepare

1. On a lab VM start a web server and let only the proxy reach it. Both commands
   last until a reboot.

   ```sh
   sudo systemd-run --collect --unit=drill-web -p DynamicUser=yes \
     -p WorkingDirectory=/usr/share/empty python3 -m http.server 8080
   RULE='rule family=ipv4 source address=<proxy-ip> port port=8080 protocol=tcp accept'
   sudo firewall-cmd --add-rich-rule="$RULE"
   ```

2. Add `{ name: drill, upstream: "http://<lab-vm-ip>:8080", tls: true }` to
   `web_services` and run `make site` for the environment with the proxy.
3. On your computer leave this running. It should print 200.

   ```sh
   while sleep 5; do echo "$(date +%T) $(curl -s -m 4 -o /dev/null -w '%{http_code}' https://drill.example.com/)"; done
   ```

## Break it

In the same shell on the lab VM:

```sh
date +%T
if (( RANDOM % 2 )); then sudo systemctl stop drill-web
else sudo firewall-cmd --remove-rich-rule="$RULE"; fi &>/dev/null
```

Detection ends when the loop stops printing 200, or when an alert arrives if one
covers this service. Write down which of them it was.

## Find the layer

Go from the client to the backend and stop at the first wrong answer.

| Layer | Check | If it fails |
|---|---|---|
| DNS | `dig +short drill.example.com @<dns-ip>` | Expected the proxy address. Check `named` and the zone |
| TLS | `curl -v https://drill.example.com/` | curl error 7 is the port, 35 or 60 is TLS. Check `nginx` and the certificate |
| Proxy | The status code from the same command | 404 is a missing site, 502 or 504 is the backend |
| Path to the backend | `sudo tail /var/log/nginx/error.log` on the proxy | `Connection refused`: no process on the port. `No route to host`: rejected by the firewall or the VM is down |
| Backend | `systemctl status drill-web`, `sudo ss -ltnp`, `sudo firewall-cmd --list-rich-rules` on the lab VM | Shows the cause |

## Restore

Repeat only the command from step 1 of Prepare that undoes the cause. The repair
ends when the loop prints 200 again. Then remove the `drill` entry and run
`make site`. On the lab VM stop `drill-web` and remove the firewall rule. The
DNS record and the site should be gone.

## Results

| Date | Broken at | Detected at | Detected by | Cause found at | Working again at | Cause |
|---|---|---|---|---|---|---|
| | | | | | | |

Detection time is detected minus broken. Repair time is working minus detected.
