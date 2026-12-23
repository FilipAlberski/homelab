#!/usr/bin/env bash
# make staging-secret must reach only the homelab cluster and never show a value.
# Runs offline with fake op and kubectl commands.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin"
touch "$tmp/homelab.conf"

cat > "$tmp/bin/op" <<'SH'
#!/bin/bash
echo "op $*" >> "$CALLS"
case "$*" in
  *op://homelab/envelopr-staging-auth/password) printf %s "$FAKE_AUTH" ;;
  *op://homelab/envelopr-staging-db/password) printf %s "$FAKE_DB" ;;
  *) exit 1 ;;
esac
SH
cat > "$tmp/bin/kubectl" <<'SH'
#!/bin/bash
echo "kubectl $*" >> "$CALLS"
[[ "$*" == "--kubeconfig $EXPECTED_CONFIG --context kubernetes-admin@homelab --namespace envelopr-staging "* ]] || exit 1
case "$*" in
  *" get node "*) [[ "$FAKE_NODE" == k8s-cp-01 ]] && echo node/k8s-cp-01 ;;
  *" get namespace "*) echo namespace/envelopr-staging ;;
  *" get secret "*) printf %s "$FAKE_EXISTING" ;;
  *" create --filename -") cat > "$RECEIVED"; echo secret/envelopr created ;;
  *) exit 1 ;;
esac
SH
chmod +x "$tmp"/bin/*

auth=$(printf 'A%.0s' {1..32})
db=$(printf 'b%.0s' {1..32})
export PATH="$tmp/bin:$PATH" CALLS="$tmp/calls" RECEIVED="$tmp/received" EXPECTED_CONFIG="$tmp/homelab.conf"
# Must be ignored.
export KUBECONFIG="$tmp/other.conf"

# run <expected: created|refused> <why> [VAR=value...]
run() {
  local want=$1 why=$2 got=refused; shift 2
  rm -f "$RECEIVED"; : > "$CALLS"
  if env FAKE_AUTH="$auth" FAKE_DB="$db" FAKE_NODE=k8s-cp-01 FAKE_EXISTING= \
    K8S_KUBECONFIG="$EXPECTED_CONFIG" OP_VAULT=homelab "$@" make staging-secret > "$tmp/output" 2>&1; then
    got=created
  fi
  [[ "$got" == "$want" ]] || { echo "FAIL: $why: $got"; cat "$tmp/output"; exit 1; }
  if [[ "$want" == refused && -e "$RECEIVED" ]]; then echo "FAIL: $why: sent a Secret"; exit 1; fi
  if grep -qE 'A{32}|b{32}' "$CALLS" "$tmp/output"; then echo "FAIL: $why: value in arguments or output"; exit 1; fi
}

run created "homelab cluster"
jq -e --arg auth "$auth" --arg db "$db" \
  '.stringData == {AUTH_SECRET: $auth, POSTGRES_PASSWORD: $db}' "$RECEIVED" >/dev/null

run refused "no kubeconfig" K8S_KUBECONFIG=
run refused "another cluster" FAKE_NODE=cka-control-plane
if grep -q '^op' "$CALLS"; then echo "FAIL: read 1Password for another cluster"; exit 1; fi
run refused "existing Secret" FAKE_EXISTING=secret/envelopr
run refused "short password" FAKE_DB=short
run refused "password that breaks the URL" FAKE_DB="$db/@"
run refused "same password twice" FAKE_DB="$auth"
run refused "missing 1Password item" OP_VAULT=other
echo "staging-secret checks passed"
