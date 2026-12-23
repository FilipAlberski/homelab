# alertmanager

Installs Alertmanager from EPEL next to Prometheus and sends its alerts to one
Telegram chat, also when they are resolved. It listens only on `127.0.0.1`.
The rules are in [roles/prometheus/files/rules](../prometheus/files/rules).

When a host is down, its other alerts are muted. `alertmanager_proxy_hosts`
lists the hosts that take all proxied services down with them.

1. Create a bot with [@BotFather](https://t.me/BotFather) and save its token as
   the password of an item named `telegram-alerts` in the `homelab` vault.
2. Send any message to the bot. Its chat ID is `message.chat.id` in the
   `getUpdates` answer of the Bot API. The URL contains the token, so do not
   share it.
3. Set both values for the `monitoring` group in the private inventory:

   ```yaml
   alertmanager_enabled: true
   alertmanager_telegram_chat_id: 123456789
   ```

4. Copy the token and configure the host:

   ```sh
   make alertmanager-secret ENV=prod HOST=monitoring-01
   make site ENV=prod SITE_OPTIONS="--limit monitoring-01"
   ```

Send a test alert on the host. It reaches Telegram after about 30 seconds and
is reported as resolved about 5 minutes later:

```sh
amtool --alertmanager.url=http://127.0.0.1:9093 alert add TestAlert \
  severity=warning --annotation=description="This is a test."
```

After a token change, repeat only `make alertmanager-secret`.

If no message arrives, count the failed attempts. The journal does not show
connection errors, because those lines contain the token and are dropped:

```sh
curl -s http://127.0.0.1:9093/metrics | grep 'failed_total{integration="telegram"'
```

Alerts stop when the monitoring server or the whole Proxmox node is down.
