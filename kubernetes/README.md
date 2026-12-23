# Kubernetes

Envelopr runs on kubeadm with PostgreSQL on a separate VM.
[roles/kubeadm](../ansible/roles/kubeadm/README.md) builds the cluster.

```
client -> NGINX (proxy VM, TLS) -> node:30080 -> Traefik -> app -> PostgreSQL
```

```
platform/argocd/     Argo CD, pinned upstream manifests
platform/traefik/    Traefik for staging
platform/traefik-prod/  Traefik for production
apps/envelopr/       base and overlays for staging and production
argocd/              example Argo CD applications
```

Traefik keeps `X-Forwarded-*` headers only from the proxy, and a NetworkPolicy
lets no other address connect. Both need the real client address, so the
Service uses `externalTrafficPolicy: Local`.

The staging database holds made-up data only and has no backup. Pods in this
namespace cannot reach the Internet, so the app's AI assistant does not work.

## What the cluster needs

| | K3s | kubeadm |
|---|---|---|
| Traefik | Install with `--disable traefik` | Nothing to turn off |
| Network policies | Built in | A CNI that enforces them, such as Calico |
| Default StorageClass | Built in (`local-path`) | Install one |

## Use

[Deploy staging](../docs/runbooks/deploy-staging.md) has the steps to install,
check, release, go back and remove. `make k8s-validate` checks the manifests
without a cluster.

The real proxy address and staging name are not in Git. They are in
`argocd/apps.yaml`, a private copy of `apps.example.yaml` that Git ignores, and
Argo CD puts them over the example values. The Secret comes from 1Password.

## Production

I run Traefik and Envelopr directly on the cluster. The Argo CD example
targets staging and would replace the production Traefik configuration.

```sh
kubectl kustomize kubernetes/platform/traefik-prod
kubectl kustomize kubernetes/apps/envelopr/overlays/prod
```

These previews use example addresses. Replace the proxy IP, database IP
(host alias and network policy) and Ingress host in a private copy. Keep the
same `AUTH_SECRET` and `APP_URL` when moving an existing installation. Store
them with `DATABASE_URL` in the `envelopr` Secret in `prod-envelopr`.
The `postgres-ca` ConfigMap holds `server.crt`. Connect to `db-01` with
`sslmode=verify-full&sslrootcert=/etc/postgres/server.crt`. Outbound traffic
is limited to PostgreSQL, so external AI services are unavailable.

### Two workers

The `prod-two-workers` overlay runs two copies of the same image. Pods of one
revision must use different hosts. A rolling update can start a third pod.
Each copy opens up to ten database connections, so allow room for all three.
The disruption budget keeps one pod available during a normal drain.

Allow both workers in PostgreSQL and test each NodePort from the proxy.
Set `upstream_peer` beside `upstream` in the service entry, using the other
worker's HTTP URL on port 30080. Check the placement and HTTPS afterwards:

```sh
kubectl -n prod-envelopr get pods -l app.kubernetes.io/name=envelopr -o wide
curl -fsS https://envelopr.example.com/healthz
```

Both workers still depend on the same Proxmox host and database. Each app
process counts login attempts separately. The app runs migrations on startup,
so check schema compatibility before changing the image.
