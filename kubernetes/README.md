# Kubernetes

Manifests for a staging copy of Envelopr, my budget app. They work on K3s or
kubeadm. [roles/kubeadm](../ansible/roles/kubeadm/README.md) builds the cluster.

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

## Use

[Deploy staging](../docs/runbooks/deploy-staging.md) has the steps to install,
check, release, go back and remove. `make k8s-validate` checks the manifests
without a cluster.

The real proxy address and staging name are not in Git. They are in
`argocd/apps.yaml`, a private copy of `apps.example.yaml` that Git ignores, and
Argo CD puts them over the example values. The Secret comes from 1Password.
