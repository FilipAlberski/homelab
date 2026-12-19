#!/bin/bash
# Exercise the Makefile with fake executables and empty state, without network access.
set -euo pipefail
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cp "$(dirname "$0")/../Makefile" "$tmp/"
cd "$tmp"
mkdir -p bin terraform/modules terraform/environments/{lab,prod}
touch terraform/environments/{lab,prod}/terraform.tfvars
export PATH="$PWD/bin:$PATH"

cat > bin/op <<'SH'
#!/bin/bash
[[ "$1 $2" == 'run --' ]] || exit 1
shift 2
export PROXMOX_VE_API_TOKEN=fixture
exec "$@"
SH
cat > bin/terraform <<'SH'
#!/bin/bash
set -eu
[[ "$PROXMOX_VE_API_TOKEN" == fixture ]]
cd "${1#-chdir=}"
case "$2" in
  plan) [[ "$3" == -out=.tfplan ]] && touch .tfplan ;;
  apply) [[ "$3" == .tfplan && -f .tfplan ]] && touch applied ;;
  *) exit 1 ;;
esac
SH
chmod +x bin/op bin/terraform

reject_apply() {
  if make apply ENV="$1" >/dev/null 2>&1 || [[ -e terraform/environments/$1/applied ]]; then
    echo "Unexpected apply in $1" >&2
    exit 1
  fi
}

export PROXMOX_VE_API_TOKEN=op://example/proxmox/password
make plan ENV=prod
reject_apply lab
touch terraform/modules/change.tf
reject_apply prod
make plan ENV=prod
touch terraform/environments/lab/change.tf
make apply ENV=prod
test -f terraform/environments/prod/applied
test ! -f terraform/environments/prod/.tfplan

export PROXMOX_VE_API_TOKEN=fixture
make plan ENV=lab
touch terraform/environments/lab/.terraform.lock.hcl
reject_apply lab
echo "Terraform workflow checks passed"
