#!/usr/bin/env bash
# Check every rule file and run every *_test.yml in this directory.
# promtool comes from the host, or from the Prometheus image when it is missing.
set -euo pipefail
cd "$(dirname "$0")/../.."

# Same version as the Prometheus package in EPEL 10.
image=quay.io/prometheus/prometheus:v3.15.1@sha256:fa3302279710be2f21a8301ec17a8b4f2301fd829bd113839b3b6b02b6f191a2

if command -v promtool >/dev/null; then
  promtool=(promtool)
elif command -v docker >/dev/null; then
  promtool=(docker run --rm --network none -v "$PWD:/repo:ro" -w /repo --entrypoint promtool "$image")
else
  echo "Install promtool or Docker to test the alert rules."
  exit 1
fi

# Telegram shows the severity and the description, so every alert needs both.
for file in ansible/roles/prometheus/files/rules/*.yml; do
  alerts=$(grep -c -- '- alert:' "$file")
  if [[ $(grep -c 'severity:' "$file") -ne $alerts || $(grep -c 'description:' "$file") -ne $alerts ]]; then
    echo "Every alert in $file needs a severity and a description."
    exit 1
  fi
done

"${promtool[@]}" check rules ansible/roles/prometheus/files/rules/*.yml
"${promtool[@]}" test rules tests/prometheus/*_test.yml
