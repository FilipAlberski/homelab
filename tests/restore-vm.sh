#!/bin/bash
# Restore a VM backup next to the original, with its network cable unplugged.
# Run as root on the Proxmox host. Without --run it only checks and prints.
#   restore-vm.sh [--run] restore ARCHIVE VMID STORAGE
#   restore-vm.sh [--run] destroy VMID
# ARCHIVE is a volume ID, for example backup:backup/vzdump-qemu-....vma.zst
set -euo pipefail

die() { echo "REFUSED: $*" >&2; exit 1; }
usage() { sed -n '4,6s/^# *//p' "$0" >&2; exit 2; }

run=0
if [[ ${1:-} == --run ]]; then run=1; shift; fi
action=${1:-}

# No real VM may use this range, so a typo cannot hit production.
check_vmid() {
  [[ $1 =~ ^9[0-9][0-9]$ ]] || die "use a VMID from 900 to 999, kept for restore tests"
}

# True only if every network card of VMID $1 is unplugged and there are $2 of them.
links_down() {
  local nets
  nets=$(qm config "$1" | grep -E '^net[0-9]+:' || true)
  [[ $(grep -c . <<< "$nets") == "$2" ]] && ! grep -qvE ',link_down=1(,|$)|^$' <<< "$nets"
}

restore() {
  local archive=$1 vmid=$2 storage=$3
  local config volumes disks size unit need=0 free cards line net start i
  check_vmid "$vmid"
  [[ $archive =~ ^[^/:]+:.*vzdump-qemu-[0-9]+- ]] || die "$archive is not the volume ID of a VM backup"

  # Fails for any VM, container or template with this ID in the cluster.
  pvesh get /cluster/nextid --vmid "$vmid" >/dev/null || die "VMID $vmid is not free"

  config=$(pvesm extractconfig "$archive" | sed '/^\[/,$d') || die "cannot read $archive"
  volumes=$(pvesm list "$storage" --vmid "$vmid") || die "cannot list $storage"
  ! grep -q ':' <<< "$volumes" || die "$storage already has disks of VMID $vmid"

  disks=$(grep -E '^(scsi|virtio|sata|ide|efidisk|tpmstate)[0-9]+:' <<< "$config" | grep -v 'media=cdrom') \
    || die "no disks in the backup"
  while read -r line; do
    [[ $line =~ ,size=([0-9]+)([KMGT]) ]] || die "unknown disk size: $line"
    size=${BASH_REMATCH[1]} unit=${BASH_REMATCH[2]}
    case $unit in
      K) need=$((need + size)) ;;
      M) need=$((need + size * 1024)) ;;
      G) need=$((need + size * 1024 ** 2)) ;;
      T) need=$((need + size * 1024 ** 3)) ;;
    esac
  done <<< "$disks"
  free=$(pvesm status --storage "$storage" | awk -v s="$storage" '$1 == s && $3 == "active" {print $6}')
  [[ $free =~ ^[0-9]+$ ]] || die "storage $storage is not active"
  # A full thin pool stops every VM on it, so keep a 20% margin.
  (( free >= need * 12 / 10 )) || die "$storage has $((free / 1024 ** 2)) GiB free, the disks need $((need / 1024 ** 2)) GiB and a 20% margin"

  cards=$(grep -cE '^net[0-9]+:' <<< "$config" || true)
  echo "$archive -> VM $vmid on $storage, $((need / 1024 ** 2)) GiB of disks, $cards network card(s) unplugged"
  grep -E '^(name|memory):' <<< "$config" || true
  if (( ! run )); then echo "Dry run, nothing changed. Add --run to restore."; return; fi

  start=$SECONDS
  qmrestore "$archive" "$vmid" --storage "$storage" --start 0
  echo "Restored after $((SECONDS - start)) s"

  # The copy has the IP and MAC address of the original.
  set -- --onboot 0 --tags restore-test
  while read -r line; do
    [[ $line =~ ^(net[0-9]+):\ (.*)$ ]] || continue
    net=$(sed -E 's/,link_down=[01]//' <<< "${BASH_REMATCH[2]}")
    set -- "$@" "--${line%%:*}" "$net,link_down=1"
  done < <(qm config "$vmid")
  qm set "$vmid" "$@" || die "could not unplug the network, do not start VM $vmid"
  links_down "$vmid" "$cards" || die "a network link is still up, do not start VM $vmid"

  qm start "$vmid"
  for ((i = 0; i < 60; i++)); do
    if qm guest cmd "$vmid" ping >/dev/null 2>&1; then
      echo "Guest agent answered after $((SECONDS - start)) s"
      return
    fi
    sleep 5
  done
  echo "No answer from the guest agent. Look at the console of VM $vmid." >&2
  exit 1
}

destroy() {
  local vmid=$1 config
  check_vmid "$vmid"
  config=$(qm config "$vmid") || die "no VM $vmid on this host"
  grep -qE '^tags: (.*;)?restore-test(;|$)' <<< "$config" || die "VM $vmid has no restore-test tag"
  grep -E '^(name|tags|(scsi|virtio|sata)[0-9]+):' <<< "$config"
  if (( ! run )); then echo "Dry run, nothing changed. Add --run to destroy VM $vmid."; return; fi
  if [[ $(qm status "$vmid") == *running* ]]; then qm stop "$vmid"; fi
  qm destroy "$vmid"
}

case "$action:$#" in
  restore:4) restore "$2" "$3" "$4" ;;
  destroy:2) destroy "$2" ;;
  *) usage ;;
esac
