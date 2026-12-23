#!/usr/bin/env bash
# make acme-secret must only copy the token: no packages, no certificate,
# no NGINX change. A regular run must never read the token.
set -euo pipefail
cd "$(dirname "$0")/../ansible"

# Task names selected by ansible-playbook, one per line, without tags.
tasks() {
  ansible-playbook -i inventories/prod/hosts.example.yml playbooks/site.yml \
    --list-tasks -e certbot_enabled=true "$@" |
    awk -F'\t' '/^      [^ ]/ { sub(/^ +/, "", $1); print $1 }'
}

fail() { echo "FAIL: $*"; exit 1; }

verify="Match every inventory host to the selected Terraform state before connecting"
expected="$verify
certbot : Read the Cloudflare token on the controller
certbot : Require a plausible token
certbot : Create the Certbot configuration directory
certbot : Write the Cloudflare credentials for Certbot"

secret_run=$(tasks --tags acme_secret)
[[ "$secret_run" == "$expected" ]] || fail "acme_secret selects other tasks:
$secret_run"

regular_run=$(tasks)
grep -qx 'certbot : Issue the certificate once; renewals belong to the timer' <<<"$regular_run" ||
  fail "regular run lost the issue task"
if grep -qE 'Cloudflare token on the controller|Write the Cloudflare credentials' <<<"$regular_run"; then
  fail "regular run reads the token"
fi

console_run=$(tasks --tags console)
if grep -q '^certbot : ' <<<"$console_run"; then
  fail "console tag runs certbot tasks"
fi

# A play with its own tag, run with --tags, also selects tasks tagged "never".
# Each of them must therefore check that its own tag was asked for.
guarded=0
while IFS=: read -r file line tags; do
  tag=$(sed -E 's/.*\[never, ([a-z_]+)\].*/\1/' <<<"$tags")
  sed -n "$((line - 1))p" "$file" | grep -qF "when: \"'$tag' in ansible_run_tags\"" ||
    fail "$file:$line has no check for its own tag"
  guarded=$((guarded + 1))
done < <(grep -rnE 'tags: .*never' roles playbooks)
[[ "$guarded" -ge 5 ]] || fail "expected at least 5 tasks tagged never, found $guarded"

echo "acme-secret tag checks passed"
