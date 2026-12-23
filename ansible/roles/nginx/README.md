# nginx

Routes HTTP requests by host name. Each entry in `nginx_sites` gets a server
block that proxies to its upstream. Any other name gets 404 from the default
server, so an unknown name never reaches a service.

The whole configuration is one `nginx.conf`, checked with `nginx -t` before it
replaces the old file. As in the bind role, the checksum is recorded after a
successful reload, so an interrupted run reloads on the next run.

A site either proxies to an `upstream` or only redirects an old name:

```yaml
nginx_sites:
  - name: app.example.com
    upstream: http://192.0.2.20:3000
    tls: true            # HTTPS, HTTP answers with 301
    max_body: 10m        # default 1m
    read_timeout: 180s   # default 60s
    buffering: false     # pass streamed responses on at once
    check_path: /healthz
  - { name: app.lab.example, redirect: "https://app.example.com" }
```

In this repo a service is one entry in `web_services`, set for the whole
environment in the private inventory, next to `bind_zone` and
`bind_proxy_address`:

```yaml
web_services_domain: example.com   # default: bind_zone
web_services:
  - name: app
    upstream: http://192.0.2.20:3000
    tls: true
```

This creates the `app` DNS record pointing to the proxy, the site
`app.example.com` and a redirect from `app.<bind_zone>`. The site options above
work here too. With `blackbox_exporter_enabled`, Prometheus also probes the
service, and `alert: false` turns its alerts off. Run `make site` without
`--limit` so that DNS, the proxy and monitoring change. A bad site entry stops
the run before any of them does.

NGINX is the only proxy in front of the backends, so it replaces
`X-Forwarded-For`, `X-Real-IP`, `X-Forwarded-Host`, `X-Forwarded-Proto` and
`X-Forwarded-Port` instead of trusting what the client sent. WebSocket
upgrades are passed on. A typo in a site option stops the run.

With `nginx_log_to_journal` a copy of the logs goes to the journal for Loki. The
[alloy role](../alloy/README.md) lists the fields.

A small backend on `127.0.0.1:8008` answers with fixed text, and `/headers`
shows the forwarded headers it received. The `proxy` group sends
`nginx_test_name` there, which lets you test DNS and routing before real
services move. After each run the controller requests every site, follows
the redirects of old names, sends forged forwarded headers to the test
backend and checks that an unknown name gets 404.

```sh
curl -H 'Host: test.lab.example' http://<proxy-ip>/
curl --resolve test.lab.example:80:<proxy-ip> http://test.lab.example/
```
