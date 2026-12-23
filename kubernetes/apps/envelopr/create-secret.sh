#!/usr/bin/env bash
# Create the Secret of the staging app from two 1Password items. Run it with
# make staging-secret. Values go only through variables and pipes, never to
# arguments, files or the screen.
set -euo pipefail

vault=${OP_VAULT:-homelab}
kubeconfig=${K8S_KUBECONFIG:-}
fail() { echo "$*" >&2; exit 1; }

# The cluster has to be named: ~/.kube/config and KUBECONFIG are not used.
[[ -f "$kubeconfig" ]] || fail 'Specify K8S_KUBECONFIG=$HOME/.kube/homelab.conf'
# Context name from the kubeadm role. The node check stops a wrong file with the same name.
kube() { kubectl --kubeconfig "$kubeconfig" --context kubernetes-admin@homelab --namespace envelopr-staging "$@"; }

node=$(kube get node k8s-cp-01 --output name) && [[ "$node" == node/k8s-cp-01 ]] ||
  fail "This is not the homelab cluster. Nothing was changed."
kube get namespace envelopr-staging --output name >/dev/null ||
  fail "Create the namespace first, see docs/runbooks/deploy-staging.md"
existing=$(kube get secret envelopr --ignore-not-found --output name)
# The database keeps its first password, so a new one here would only break the app.
[[ -z "$existing" ]] || fail "The Secret already exists. Nothing was changed."

auth_secret=$(op read --no-newline "op://$vault/envelopr-staging-auth/password")
db_password=$(op read --no-newline "op://$vault/envelopr-staging-db/password")
# Letters and digits only: the database password becomes part of a URL.
for value in "$auth_secret" "$db_password"; do
  [[ "$value" =~ ^[A-Za-z0-9]{32,128}$ ]] || fail "Both passwords need 32 to 128 letters and digits."
done
[[ "$auth_secret" != "$db_password" ]] || fail "Use two different passwords."

# printf is a shell builtin, so the values do not show up in the process list.
printf '{"apiVersion":"v1","kind":"Secret","metadata":{"name":"envelopr"},"stringData":{"AUTH_SECRET":"%s","POSTGRES_PASSWORD":"%s"}}' \
  "$auth_secret" "$db_password" | kube create --filename -
