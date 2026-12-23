#!/usr/bin/env bash
# Tell node_exporter whether a newer kernel is installed than the running one.
set -euo pipefail

out=/var/lib/prometheus/node-exporter
running=$(uname -r)
newest=$(find /usr/lib/modules -mindepth 2 -maxdepth 2 -name vmlinuz -printf '%h\n' | sed 's|.*/||' | sort -V | tail -n 1)

required=0
if [[ -n "$newest" && "$newest" != "$running" ]]; then required=1; fi

# A rename is atomic, so node_exporter never reads half a file.
tmp=$(mktemp "$out/.reboot.XXXXXX")
trap 'rm -f "$tmp"' EXIT
cat >"$tmp" <<EOF
# HELP homelab_reboot_required 1 if a newer kernel waits for a reboot.
# TYPE homelab_reboot_required gauge
homelab_reboot_required $required
EOF
chmod 0644 "$tmp"
mv "$tmp" "$out/reboot_required.prom"
