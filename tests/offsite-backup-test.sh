#!/usr/bin/env bash
# Run the off-site backup scripts with a fake restic.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp"/bin "$tmp"/data/{inbox,state,metrics}
export OFFSITE_DATA=$tmp/data PATH="$tmp/bin:$PATH" CALLS=$tmp/calls

ansible localhost -c local -i localhost, -m ansible.builtin.template \
  -e @ansible/roles/offsite_backup/defaults/main.yml -e offsite_backup_database_host=localhost \
  -e offsite_backup_sender_key=set -e ansible_host=192.0.2.1 -e ansible_managed=test \
  -a "src=$PWD/ansible/roles/offsite_backup/templates/offsite-backup.j2 dest=$tmp/bin/offsite-backup mode=0755" >/dev/null
ansible localhost -c local -i localhost, -m ansible.builtin.template -e ansible_managed=test \
  -a "src=$PWD/ansible/roles/offsite_backup/templates/offsite-receive.j2 dest=$tmp/bin/offsite-receive mode=0755" >/dev/null

# Fails for the words in FAIL, so a test can break one step.
cat >"$tmp/bin/offsite-restic" <<'F'
#!/usr/bin/env bash
echo "$*" >>"$CALLS"
[[ -z "${FAIL:-}" || "$*" != *"$FAIL"* ]]
F
chmod +x "$tmp/bin/offsite-restic"

fail() { echo "FAIL: $1"; exit 1; }
metric() { awk -v name="$1" '$1 == name {print $2}' "$tmp/data/metrics/offsite_backup.prom"; }
success=homelab_offsite_backup_last_success_timestamp_seconds
sum() { sha256sum "$1" | cut -d' ' -f1; }

echo content >"$tmp/file"; tar -C "$tmp" -cf "$tmp/send.tar" file
{ sum "$tmp/send.tar"; cat "$tmp/send.tar"; } | offsite-receive >/dev/null
cmp "$tmp/send.tar" "$tmp/data/inbox/files.tar" || fail "received file differs"
{ sum "$tmp/send.tar"; head -c 700 "$tmp/send.tar"; } | offsite-receive 2>/dev/null && fail "cut file accepted"
offsite-receive <"$tmp/send.tar" 2>/dev/null && fail "file without checksum accepted"
cmp "$tmp/send.tar" "$tmp/data/inbox/files.tar" || fail "bad upload replaced the good file"
[[ $(find "$tmp/data/inbox" -type f | wc -l) -eq 1 ]] || fail "temporary files left"

FAIL="--tag database" offsite-backup 2>/dev/null && fail "a failed database copy was hidden"
[[ $(metric homelab_offsite_backup_last_run_success) == 0 ]] || fail "failure not in the metrics"
[[ $(metric "$success{source=\"database\"}") == 0 ]] || fail "failed copy counted"
[[ $(metric "$success{source=\"files\"}") -gt 0 ]] || fail "files were skipped after the database failed"

offsite-backup || fail "a good run failed"
[[ $(metric homelab_offsite_backup_last_run_success) == 1 ]] || fail "good run not in the metrics"
[[ $(metric "$success{source=\"database\"}") -gt 0 ]] || fail "database copy not counted"
[[ $(grep -c -- '--tag files' "$CALLS") -eq 1 ]] || fail "the same files were sent twice"
[[ $(grep -c '^check' "$CALLS") -eq 1 ]] || fail "the weekly check ran every time"
echo "off-site backup scripts: OK"
