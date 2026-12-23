# Deploy staging

Use a separate cluster for this example. Its Traefik Application would
replace the production controller and stop routing production traffic.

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
  'ghcr.io/filipalberski/envelopr:sha-<full-commit>' --format '{{.Manifest.Digest}}'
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
```

Replace both placeholders before applying. On the first start the app may
restart until PostgreSQL is ready.

```sh
kubectl apply -f kubernetes/argocd/apps.yaml
```

Run the [rollout check](#rollout-check) before adding the DNS record.

### Rollout check

Run this from the repository root. Check that the commit and digest printed
for `origin/main` match the release you want. An earlier rollout can still
show as successful while Argo CD is fetching the change.

```sh
git fetch origin main &&
git rev-parse origin/main &&
git show origin/main:kubernetes/apps/envelopr/overlays/staging/kustomization.yaml | grep 'digest:'
```

```sh
kubectl -n argocd get applications traefik envelopr-staging \
  -o custom-columns=NAME:.metadata.name,COMMIT:.status.sync.revision,SYNC:.status.sync.status,HEALTH:.status.health.status
```

Wait until both rows show that commit, `Synced` and `Healthy`. Then check
that the rollout finishes and the image ends in the expected `@sha256:…`.

```sh
kubectl -n envelopr-staging rollout status deployment/envelopr --timeout=300s &&
kubectl -n envelopr-staging get deployment envelopr \
  -o jsonpath='{.spec.template.spec.containers[?(@.name=="envelopr")].image}{"\n"}'
```

## 5. Demo data

The first account becomes admin. Keep staging off DNS and NGINX until setup
succeeds. Forward the service to your machine only and leave this running:

```sh
kubectl -n envelopr-staging port-forward --address 127.0.0.1 service/envelopr 13000:80
```

In another terminal, open the Envelopr checkout with Node from `.nvmrc`.
Check the homelab vault for `envelopr-staging-demo`. If absent, generate a
32-character password there for `demo@example.com`. Stop on a vault error
or duplicate items.

Make a local copy of `apps/api/scripts/seed-demo.ts` called `seed-local.ts`.
Keep the HTTPS origin for the request headers. Change these lines in the copy:

```diff
-import { randomBytes } from "node:crypto";
+import { execFileSync } from "node:child_process";
-  const response = await fetch(`${origin}${path}`, {
+  const response = await fetch(`http://127.0.0.1:13000${path}`, {
+    redirect: "error",
-const password = randomBytes(12).toString("base64url");
+const password = execFileSync("op", ["read", "--no-newline",
+  "op://homelab/envelopr-staging-demo/password"], { encoding: "utf8" });
-console.log(`Demo budget created at ${origin}\nEmail:    ${email}\nPassword: ${password}`);
+console.log("Demo budget created");
```

Use the staging URL from `apps.yaml`:

```sh
node seed-local.ts 'https://envelopr-staging.<domain>' &&
curl -fsS http://127.0.0.1:13000/api/instance |
  jq -e '.needsSetup == false and .allowRegistration == false'
```

Proceed only after both checks pass. If setup failed after registration,
the account may already exist. Keep the route closed and check the app logs.
Stop the port forward with Ctrl-C and discard the local copy.

## 6. Name and proxy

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

## 7. Check

```sh
curl -i 'https://envelopr-staging.<domain>/healthz'   # 200 {"status":"ok"}
curl -m 5 'http://<worker-ip>:30080/'                 # must time out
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
kubectl -n argocd annotate application envelopr-staging argocd.argoproj.io/refresh=normal --overwrite
```

Repeat the [rollout check](#rollout-check) and step 7.

A version that never becomes ready does not replace the old pod, so the site
keeps working. The application turns `Degraded` after 5 minutes. To see why:

```sh
kubectl -n envelopr-staging get pods
kubectl -n envelopr-staging describe pod '<new-pod-name>'   # the image cannot be pulled
kubectl -n envelopr-staging logs '<new-pod-name>'           # the app stops
```

Before going back, check that the older version works with the current
database schema. Reverting the image leaves migrations in place. Argo CD
follows Git, so revert the digest change with `git revert` and merge.
Repeat the [rollout check](#rollout-check) with the new commit and the old
digest, then repeat step 7.

## Remove

Remove the `web_services` entry and run `make site ENV=prod` first. This deletes
the database too:

```sh
kubectl -n argocd delete application envelopr-staging
kubectl delete namespace envelopr-staging
```
