#!/bin/bash
# Run restore-vm.sh against fake Proxmox commands, without a Proxmox host.
set -euo pipefail
script="$(cd "$(dirname "$0")" && pwd)/restore-vm.sh"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir "$tmp/bin"
export PATH="$tmp/bin:$PATH" FAKE="$tmp/state"

# The state directory holds one config per VM, and calls.log lists every change.
cat > "$tmp/bin/pvesh" <<'SH'
#!/bin/bash
# get /cluster/nextid --vmid ID
[[ $* == "get /cluster/nextid --vmid $4" ]] || exit 99
[[ ! -e $FAKE/$4.conf && ! -e $FAKE/api_down ]] || { echo "not free" >&2; exit 255; }
echo "$4"
SH
cat > "$tmp/bin/pvesm" <<'SH'
#!/bin/bash
case $1 in
  extractconfig) cat "$FAKE/archive" ;;
  list) echo 'Volid Format Type Size VMID'; cat "$FAKE/volumes" ;;
  status)
    echo 'Name Type Status Total (KiB) Used (KiB) Available (KiB) %'
    echo "fast lvmthin $(cat "$FAKE/storage") 50.00%" ;;
  *) exit 99 ;;
esac
SH
cat > "$tmp/bin/qmrestore" <<'SH'
#!/bin/bash
echo "qmrestore $*" >> "$FAKE/calls.log"
[[ ! -e $FAKE/restore_fails ]] || exit 1
cp "$FAKE/archive" "$FAKE/$2.conf"
SH
cat > "$tmp/bin/qm" <<'SH'
#!/bin/bash
conf=$FAKE/$2.conf
case $1 in
  config) cat "$conf" ;;
  status) echo 'status: running' ;;
  guest) [[ ! -e $FAKE/no_agent ]]; exit ;;
  *) echo "qm $*" >> "$FAKE/calls.log" ;;
esac
if [[ $1 == set ]]; then
  [[ ! -e $FAKE/set_fails ]] || exit 1
  [[ ! -e $FAKE/set_ignored ]] || exit 0
  shift 2
  while (( $# )); do
    grep -v "^${1#--}:" "$conf" > "$conf.new" || true
    echo "${1#--}: $2" >> "$conf.new"
    mv "$conf.new" "$conf"
    shift 2
  done
fi
SH
printf '#!/bin/bash\n' > "$tmp/bin/sleep"
chmod +x "$tmp/bin/"*

archive=backup:backup/vzdump-qemu-232-2030_01_01-06_00_00.vma.zst
failures=0
fail() { echo "FAILED: $*" >&2; cat "$tmp/out" >&2; failures=$((failures + 1)); }

reset() {
  rm -rf "$FAKE"
  mkdir "$FAKE"
  touch "$FAKE/volumes" "$FAKE/calls.log"
  # 100 GiB free in KiB, the disks below have 60 GiB.
  echo 'active 209715200 104857600 104857600' > "$FAKE/storage"
  cat > "$FAKE/archive" <<'CONF'
#qmdump#map:scsi0:drive-scsi0:fast:raw:
ide2: fast:vm-232-cloudinit,media=cdrom,size=4M
memory: 4096
name: db-01
net0: virtio=BC:24:11:00:00:01,bridge=vmbr0,firewall=1
net1: virtio=BC:24:11:00:00:02,bridge=vmbr1,link_down=0,tag=20
onboot: 1
scsi0: fast:vm-232-disk-0,iothread=1,size=20G,ssd=1
scsi1: fast:vm-232-disk-1,size=40G
tags: terraform
CONF
  cp "$FAKE/archive" "$FAKE/232.conf"
}

# check WANT_RC NAME ARGS...
check() {
  local want=$1 name=$2 rc=0
  shift 2
  "$script" "$@" > "$tmp/out" 2>&1 || rc=$?
  [[ $rc == "$want" ]] || fail "$name: rc=$rc, want $want"
}
no_changes() { [[ ! -s $FAKE/calls.log ]] || { cat "$FAKE/calls.log" >&2; fail "$1 changed something"; }; }
not_started() { ! grep -q '^qm start' "$FAKE/calls.log" || fail "$1 started the VM"; }

# refuse NAME ARGS...: must stop with a clear message before any change
refuse() {
  local name=$1
  shift
  check 1 "$name" --run "$@"
  grep -q '^REFUSED: ' "$tmp/out" || fail "$name: no reason given"
  no_changes "$name"
}

reset; check 0 "dry run" restore "$archive" 950 fast; no_changes "dry run"
grep -q '60 GiB of disks, 2 network' "$tmp/out" || fail "dry run: wrong summary"

reset; check 0 "restore" --run restore "$archive" 950 fast
grep -qx "qmrestore $archive 950 --storage fast --start 0" "$FAKE/calls.log" || fail "restore: wrong qmrestore call"
grep -qx 'net0: virtio=BC:24:11:00:00:01,bridge=vmbr0,firewall=1,link_down=1' "$FAKE/950.conf" || fail "net0 is not unplugged"
grep -qx 'net1: virtio=BC:24:11:00:00:02,bridge=vmbr1,tag=20,link_down=1' "$FAKE/950.conf" || fail "net1 is not unplugged"
grep -qx 'onboot: 0' "$FAKE/950.conf" || fail "the copy starts with the host"
[[ $(tail -1 "$FAKE/calls.log") == 'qm start 950' ]] || fail "start is not the last step"
[[ $(< "$FAKE/archive") == "$(< "$FAKE/232.conf")" ]] || fail "the original VM changed"
: > "$FAKE/calls.log"; refuse "restore over the copy" restore "$archive" 950 fast
: > "$FAKE/calls.log"
check 0 "destroy dry run" destroy 950; no_changes "destroy dry run"
check 0 "destroy" --run destroy 950
[[ $(cat "$FAKE/calls.log") == $'qm stop 950\nqm destroy 950' ]] || fail "destroy: wrong calls"

reset; refuse "production VMID" restore "$archive" 232 fast
refuse "VMID outside the range" restore "$archive" 1950 fast
refuse "plain file" restore /backup/vzdump-qemu-232-x.vma.zst 950 fast
refuse "container backup" restore backup:backup/vzdump-lxc-232-x.tar.zst 950 fast
reset; echo 'name: other' > "$FAKE/950.conf"; refuse "used VMID" restore "$archive" 950 fast
reset; touch "$FAKE/api_down"; refuse "no answer from the cluster" restore "$archive" 950 fast
reset; echo 'fast:vm-950-disk-0 raw images 1 950' > "$FAKE/volumes"; refuse "leftover disk" restore "$archive" 950 fast
reset; echo 'active 209715200 138412032 71303168' > "$FAKE/storage"; refuse "too little space" restore "$archive" 950 fast
reset; echo 'inactive 0 0 0' > "$FAKE/storage"; refuse "inactive storage" restore "$archive" 950 fast
reset; refuse "unknown storage" restore "$archive" 950 other
reset; : > "$FAKE/archive"; refuse "empty archive config" restore "$archive" 950 fast
reset; rm "$FAKE/archive"; refuse "missing archive" restore "$archive" 950 fast
reset; refuse "destroy production" destroy 232
echo 'tags: terraform' > "$FAKE/950.conf"; refuse "destroy without the tag" destroy 950
refuse "destroy a missing VM" destroy 951

for fault in restore_fails set_fails set_ignored; do
  reset; touch "$FAKE/$fault"
  check 1 "$fault" --run restore "$archive" 950 fast; not_started "$fault"
done
reset; touch "$FAKE/no_agent"; check 1 "no guest agent" --run restore "$archive" 950 fast
reset; check 2 "no arguments"; check 2 "missing argument" --run restore "$archive" 950

if (( failures )); then
  echo "$failures restore-vm checks failed" >&2
  exit 1
fi
echo "restore-vm checks passed"
