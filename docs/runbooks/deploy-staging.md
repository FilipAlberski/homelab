# Deploy staging

Puts the staging copy of Envelopr on the Kubernetes cluster. Argo CD reads the
manifests from `main`, so merge changes first. How the parts fit together is in
[kubernetes/README.md](../../kubernetes/README.md).

Every command below uses this cluster only:

```sh
export KUBECONFIG=$HOME/.kube/homelab.conf
kubectl get nodes   # must show k8s-cp-01 and k8s-worker-01, both Ready
```

## 1. Image

The package has to be public. Print its digest without logging in, then put it
in `kubernetes/apps/envelopr/overlays/staging/kustomization.yaml` and merge:

```sh
docker buildx imagetools inspect \
  ghcr.io/filipalberski/envelopr:sha-<full commit> --format '{{.Manifest.Digest}}'
```

## 2. Platform

```sh
kubectl apply --server-side -k kubernetes/platform/argocd
kubectl -n argocd wait deployment --all --for=condition=Available --timeout=300s
```

## 3. Secret

Two 1Password items, `envelopr-staging-auth` and `envelopr-staging-db`, each
with a password of 32 letters and digits:

```sh
kubectl apply -f kubernetes/apps/envelopr/overlays/staging/namespace.yaml
make staging-secret K8S_KUBECONFIG=$HOME/.kube/homelab.conf
```

The command refuses any other cluster and never replaces an existing Secret.
PostgreSQL keeps the password from its first start, so changing it only in
1Password breaks nothing and changes nothing.

## 4. Application

Create the private copy of the Argo CD applications. The second command must
print nothing:

```sh
sed -e 's/192\.0\.2\.11/<proxy-ip>/' \
    -e 's/envelopr-staging\.example\.com/envelopr-staging.<domain>/' \
    kubernetes/argocd/apps.example.yaml > kubernetes/argocd/apps.yaml
grep -nE '192\.0\.2\.|example\.com' kubernetes/argocd/apps.yaml
kubectl apply -f kubernetes/argocd/apps.yaml
kubectl -n argocd wait application --all \
  --for=jsonpath='{.status.health.status}'=Healthy --timeout=600s
```

On the first start the app may restart until PostgreSQL is ready.

## 5. Name and proxy

Only when the app is healthy, because `make site` checks every service. Add this
to `web_services` in the private inventory and run `make site ENV=prod`:

```yaml
- name: envelopr-staging
  upstream: http://192.0.2.241:30080   # worker, not the control plane
  tls: true
  max_body: 10m
  check_path: /healthz
  alert: false   # probed, but no message when staging is down
```

While staging is down, `make site` reports a failed check on the proxy. Remove
the entry if the cluster stays off for longer.

## 6. Demo data

Do this right away: the first visitor of an empty instance becomes its admin.
In a clone of the Envelopr repository, with the Node.js version from `.nvmrc`:

```sh
set -o pipefail
node apps/api/scripts/seed-demo.ts https://envelopr-staging.<domain> |
  jq -Rs 'capture("Password: (?<p>\\S+)") | {title: "envelopr-staging-demo", category: "LOGIN", fields: [
    {id: "username", type: "STRING", purpose: "USERNAME", label: "username", value: "demo@example.com"},
    {id: "password", type: "CONCEALED", purpose: "PASSWORD", label: "password", value: .p}]}' |
  op item create --vault=homelab - >/dev/null
```

The password goes straight to 1Password. If that step failed, set a new one with
`kubectl -n envelopr-staging exec -it deploy/envelopr -- envelopr reset-password demo@example.com`.

## 7. Check

```sh
curl -i https://envelopr-staging.<domain>/healthz   # 200 {"status":"ok"}
curl -m 5 http://<worker-ip>:30080/                 # must time out
kubectl -n envelopr-staging get pods,ingress
```

Log in as the demo user. In Grafana, Explore shows
`probe_success{instance="envelopr-staging.<domain>"}`.

| Answer | Look at |
|---|---|
| 502, 503 or 504 | App: `kubectl -n envelopr-staging describe pods`. Then the worker, its firewall and `kubectl -n traefik get pods -o wide` |
| 404 | The host in `apps.yaml` differs from the `web_services` name |

## Release and go back

Change the digest and merge. Argo CD checks Git every few minutes, or at once
after:

```sh
kubectl -n argocd annotate application envelopr-staging argocd.argoproj.io/refresh=normal
kubectl -n envelopr-staging rollout status deployment/envelopr
```

A version that never becomes ready does not replace the old pod, so the site
keeps working. The application turns `Degraded` after 5 minutes. To see why:

```sh
kubectl -n envelopr-staging get pods
kubectl -n envelopr-staging describe pod <new pod>   # the image cannot be pulled
kubectl -n envelopr-staging logs <new pod>           # the app stops
```

Go back with `git revert` of the digest change and merge. Do not use
`kubectl rollout undo`: Argo CD sets the version from Git again. A revert does
not undo database migrations, so the older version must work with the newer
schema.

## Remove

Remove the `web_services` entry and run `make site ENV=prod` first. This deletes
the database too:

```sh
kubectl -n argocd delete application envelopr-staging
kubectl delete namespace envelopr-staging
```
