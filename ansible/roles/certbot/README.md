# certbot

Issues one Let's Encrypt certificate with the Cloudflare DNS-01 challenge,
so it works for wildcard names and for hosts that are not reachable from the
Internet. Certbot comes from EPEL. `certbot-renew.timer` renews it, and a
deploy hook reloads NGINX only after `nginx -t` passes.

The Cloudflare token needs Zone DNS Edit on one zone. It lives in 1Password
and reaches the host only through `make acme-secret`. That target runs just
the `acme_secret` tag: it writes `/etc/letsencrypt/cloudflare.ini`
(root:root 0600) without logging it, and installs or issues nothing.
Regular runs only check that the file exists. Run it again after rotating
the token.

First deployment: copy the token, test against the staging CA, then issue
the real certificate.

```sh
make acme-secret ENV=prod HOST=proxy-01
make site ENV=prod SITE_OPTIONS="--limit proxy-01 -e certbot_dry_run=true"
make site ENV=prod SITE_OPTIONS="--limit proxy-01"
sudo certbot renew --dry-run --run-deploy-hooks   # on the host
```

The certificate is issued once. To change its names, run `certbot certonly`
with `--expand` or delete the lineage first.
