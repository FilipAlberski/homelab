#!/bin/bash
# Run compare-dns.sh against a fake dig, without network access.
set -euo pipefail
script="$(cd "$(dirname "$0")" && pwd)/compare-dns.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin"

# Answers come from FAKE_DNS lines: "server name result".
cat > "$tmp/bin/dig" <<'SH'
#!/bin/bash
server=${1#@}
name=${@: -2:1}
result=$(awk -v s="$server" -v n="$name" '$1 == s && $2 == n {print $3}' "$FAKE_DNS")
case $result in
  TIMEOUT|'') echo ';; connection timed out; no servers could be reached'; exit 9 ;;
  SERVFAIL|NXDOMAIN|REFUSED) echo ";; ->>HEADER<<- opcode: QUERY, status: $result, id: 1" ;;
  NODATA) echo ';; ->>HEADER<<- opcode: QUERY, status: NOERROR, id: 1' ;;
  *)
    echo ';; ->>HEADER<<- opcode: QUERY, status: NOERROR, id: 1'
    echo ";$name. IN A"
    for ip in ${result//,/ }; do echo "$name. 300 IN A $ip"; done ;;
esac
SH
chmod +x "$tmp/bin/dig"
export PATH="$tmp/bin:$PATH" FAKE_DNS="$tmp/answers"

failures=0
# check WANT_RC OLD_RESULT NEW_RESULT [EXPECTED]
check() {
  local want=$1 rc=0
  printf 'old n %s\nnew n %s\n' "$2" "$3" > "$FAKE_DNS"
  echo "n ${4:-}" | "$script" old new > "$tmp/out" || rc=$?
  if [[ $rc != "$want" ]]; then
    echo "FAILED: old=$2 new=$3 expected=${4:-none} rc=$rc, want $want" >&2
    cat "$tmp/out" >&2
    failures=$((failures + 1))
  fi
}

check 0 192.0.2.10 192.0.2.10
check 0 192.0.2.10,192.0.2.11 192.0.2.11,192.0.2.10
check 1 192.0.2.10 192.0.2.11
check 1 TIMEOUT TIMEOUT
check 1 SERVFAIL SERVFAIL
check 1 REFUSED REFUSED
check 1 NXDOMAIN NXDOMAIN
check 1 NODATA NODATA
check 1 192.0.2.10 TIMEOUT
check 1 TIMEOUT 192.0.2.10
check 0 NXDOMAIN NXDOMAIN NXDOMAIN
check 0 TIMEOUT NXDOMAIN NXDOMAIN
check 1 NXDOMAIN SERVFAIL NXDOMAIN
check 1 NXDOMAIN TIMEOUT NXDOMAIN
check 0 NODATA NODATA NODATA
check 1 NODATA NXDOMAIN NODATA
check 0 192.0.2.10 192.0.2.20 192.0.2.20
check 1 192.0.2.10 192.0.2.10 192.0.2.20
check 1 192.0.2.20 SERVFAIL 192.0.2.20
# Errors are not valid expectations, even when the server returns them.
check 1 SERVFAIL SERVFAIL SERVFAIL
check 1 TIMEOUT TIMEOUT TIMEOUT
check 1 REFUSED REFUSED REFUSED

# input WANT_RC TEXT: validation of the names list itself
input() {
  local want=$1 rc=0
  printf 'old n 192.0.2.10\nnew n 192.0.2.10\nold m 192.0.2.10\nnew m 192.0.2.10\n' > "$FAKE_DNS"
  printf '%b' "$2" | "$script" old new > "$tmp/out" 2>&1 || rc=$?
  if [[ $rc != "$want" ]]; then
    echo "FAILED: input '$2' rc=$rc, want $want" >&2
    cat "$tmp/out" >&2
    failures=$((failures + 1))
  fi
}

input 1 ''
input 1 '\n\n'
input 1 '# only a comment\n'
input 0 '# comment\n\nn\n'
input 1 'n foo\n'
input 1 'n nxdomain\n'
input 1 'n SERVFAIL\n'
input 1 'n TIMEOUT\n'
input 1 'n 192.0.2.300\n'
input 1 'n 192.0.2\n'
input 1 'n 192.0.2.10,\n'
input 1 'n 2001:db8::1\n'
input 1 'n 192.0.2.10 extra\n'
input 1 'n\nm foo\n'
input 0 'n 192.0.2.10\n'

printf 'old n 192.0.2.10,192.0.2.11\nnew n 192.0.2.10,192.0.2.11\n' > "$FAKE_DNS"
rc=0; echo 'n 192.0.2.11,192.0.2.10' | "$script" old new > "$tmp/out" || rc=$?
[[ $rc == 0 ]] || { echo "FAILED: unsorted expected list rc=$rc" >&2; failures=$((failures + 1)); }

if (( failures )); then
  echo "$failures compare-dns checks failed" >&2
  exit 1
fi
echo "compare-dns checks passed"
