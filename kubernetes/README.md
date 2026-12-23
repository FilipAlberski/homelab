# Kubernetes

Manifests for a staging copy of Envelopr, my budget app. They work on K3s or
kubeadm. The cluster itself is not built here yet.

```
client -> NGINX (proxy VM, TLS) -> node:30080 -> Traefik -> app -> PostgreSQL
```

```
platform/argocd/     Argo CD, pinned upstream manifests
platform/traefik/    Traefik on every node, reads plain Ingress objects
apps/envelopr/       base and the staging overlay with its own database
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

## Install

1. Put the image owner and digest in
   `apps/envelopr/overlays/staging/kustomization.yaml` and merge it.
2. Install Argo CD:

   ```sh
   kubectl apply --server-side -k kubernetes/platform/argocd
   ```

3. Create the Secret. Git holds only its name. The password goes into
   a URL, so use letters and digits only.

   ```sh
   kubectl apply -f kubernetes/apps/envelopr/overlays/staging/namespace.yaml
   random() { openssl rand -hex 32 | tr -d '\n'; }
   kubectl -n envelopr-staging create secret generic envelopr \
     --from-file=AUTH_SECRET=<(random) --from-file=POSTGRES_PASSWORD=<(random)
   ```

   A private image also needs a token that can only read packages:

   ```sh
   read -rs TOKEN
   kubectl -n envelopr-staging create secret generic ghcr-pull \
     --type=kubernetes.io/dockerconfigjson --from-file=.dockerconfigjson=<(
       printf '{"auths":{"ghcr.io":{"auth":"%s"}}}' \
         "$(printf 'OWNER:%s' "$TOKEN" | base64 | tr -d '\n')")
   ```

4. Copy `argocd/apps.example.yaml` to `argocd/apps.yaml`, fill in the real
   values and apply it:

   ```sh
   kubectl apply -f kubernetes/argocd/apps.yaml
   kubectl -n argocd get applications
   ```

5. Add the service to `web_services` in the private inventory and run
   `make site`:

   ```yaml
   - name: envelopr-staging
     upstream: http://192.0.2.60:30080   # a node that runs Traefik
     tls: true
   ```

On the first start the app restarts a few times until PostgreSQL is ready.

## Release and go back

Change the digest in the staging overlay and merge. Argo CD checks Git every
few minutes. If the new version never becomes ready, the old pod keeps serving
and the application stays `Progressing`, then `Degraded`.

To go back, `git revert` the commit. This does not undo database migrations,
so the older version must work with the newer schema.

## Check

```sh
make k8s-validate
kubectl -n envelopr-staging get pods,ingress
kubectl -n traefik logs daemonset/traefik
# From any machine except the proxy this must time out:
curl -m 5 http://<node-ip>:30080/
```
