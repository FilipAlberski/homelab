#!/bin/bash
# Compare A answers of two resolvers before moving clients.
# Usage: tests/compare-dns.sh OLD_IP NEW_IP < names.txt
#
# Each line is "name" or "name expected". Blank lines and # are skipped.
#   name             both resolvers must return the same, non-empty A answer
#   name 192.0.2.1   the new resolver must return this (comma-separated IPv4 list)
#   name NXDOMAIN    the new resolver must say the name does not exist
#   name NODATA      the name exists on the new resolver without an A record
# Timeouts, SERVFAIL and REFUSED never pass. Any other expected value, an extra
# column or an input without names is an error.
set -euo pipefail
old=${1:?old resolver}
new=${2:?new resolver}
fail=0
count=0

answer() {
  local out status
  out=$(dig "@$1" +tries=2 +time=3 "$2" A 2>&1) || { echo TIMEOUT; return; }
  status=$(sed -n 's/.*status: \([A-Z]*\).*/\1/p' <<<"$out")
  if [[ -z $status ]]; then echo NOREPLY; return; fi
  if [[ $status != NOERROR ]]; then echo "$status"; return; fi
  out=$(awk '!/^;/ && $4 == "A" {print $5}' <<<"$out" | sort | paste -sd, -)
  echo "${out:-NODATA}"
}

ipv4_list() {
  local ip octet ips
  [[ -n $1 ]] || return 1
  IFS=, read -ra ips <<<"$1"
  [[ ${#ips[@]} -gt 0 && $1 != *, ]] || return 1
  for ip in "${ips[@]}"; do
    [[ $ip =~ ^([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})\.([0-9]{1,3})$ ]] || return 1
    for octet in "${BASH_REMATCH[@]:1}"; do
      (( 10#$octet <= 255 )) || return 1
    done
  done
}

while read -r name expected extra; do
  [[ -z $name || $name == \#* ]] && continue
  count=$((count + 1))
  if [[ -n $extra ]] || ! { [[ -z $expected || $expected == NXDOMAIN || $expected == NODATA ]] || ipv4_list "$expected"; }; then
    printf 'BAD  %-40s expected IPv4 list, NXDOMAIN or NODATA, got: %s\n' "$name" "$expected${extra:+ $extra}"
    fail=1
    continue
  fi
  # Sort the expected list the same way as the answers.
  [[ $expected == *,* ]] && expected=$(tr , '\n' <<<"$expected" | sort | paste -sd, -)
  a=$(answer "$old" "$name")
  b=$(answer "$new" "$name")
  if [[ -n $expected ]]; then
    [[ $b == "$expected" ]] && result=OK || result=DIFF
  else
    ipv4_list "$a" && [[ $b == "$a" ]] && result=OK || result=DIFF
  fi
  [[ $result == OK ]] || fail=1
  printf '%-4s %-40s old=%-28s new=%s\n' "$result" "$name" "$a" "$b"
done
if (( count == 0 )); then
  echo "No names to compare" >&2
  exit 1
fi
exit "$fail"
