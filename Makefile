SHELL := /bin/bash
.SHELLFLAGS := -euo pipefail -c
.DEFAULT_GOAL := help

ENV ?= lab
ifneq ($(ENV),lab)
ifneq ($(ENV),prod)
$(error ENV must be lab or prod)
endif
endif
TF_DIR := terraform/environments/$(ENV)
TF_PLAN := $(TF_DIR)/.tfplan
TF_PLAN_SUM := $(TF_DIR)/.tfplan.sources.sha256
ANSIBLE_DIR := ansible
INVENTORY := inventories/$(ENV)/hosts.yml
OP_VAULT ?= homelab
ROOT = 0
CHECK = 0
export HOST OP_VAULT ROOT CHECK

# Checksum of everything that shapes a plan. apply refuses a plan whose sources changed.
tf_sources_sum = find terraform/modules $(TF_DIR) -type f \( -name '*.tf' -o -name '*.tfvars' -o -name '.terraform.lock.hcl' \) -not -path '*/.terraform/*' -print0 \
	| sort -z | xargs -0 shasum -a 256 | shasum -a 256 | cut -d' ' -f1

.PHONY: help
help: ## Show this help
	@awk 'BEGIN {FS = ":.*## "} /^[a-zA-Z_-]+:.*## / {printf "  \033[36m%-16s\033[0m %s\n", $$1, $$2}' $(MAKEFILE_LIST)

# --- Checks that need no infrastructure access --------------------------------

.PHONY: check
check: fmt-check lint ansible-syntax workflow-test dns-compare-test restore-vm-test offsite-backup-test staging-secret-test bind-rpz-test nginx-test web-services-test acme-secret-test prometheus-test tf-validate tf-test ## Check both environments without contacting Proxmox

.PHONY: lint
lint: ## Lint YAML, Ansible and Terraform files
	yamllint --strict .
	cd $(ANSIBLE_DIR) && ansible-lint playbooks/site.yml roles molecule ../tests/*-test.yml
	tflint --chdir=terraform --recursive --config=$(CURDIR)/.tflint.hcl

.PHONY: workflow-test
workflow-test: ## Test plan guards and token handling with local stand-ins
	bash tests/terraform-workflow.sh

.PHONY: dns-compare-test
dns-compare-test: ## Test the resolver comparison script with a fake dig
	bash tests/compare-dns-test.sh

.PHONY: restore-vm-test
restore-vm-test: ## Test the VM restore script with fake Proxmox commands
	bash tests/restore-vm-test.sh

.PHONY: offsite-backup-test
offsite-backup-test: ## Test the off-site backup scripts with a fake restic
	bash tests/offsite-backup-test.sh

.PHONY: staging-secret-test
staging-secret-test: ## Check that make staging-secret refuses other clusters and never shows a value
	bash tests/staging-secret-test.sh

.PHONY: bind-rpz-test
bind-rpz-test: ## Render the bind templates and check which names reach the policy zone
	ansible-playbook tests/bind-rpz-test.yml

.PHONY: nginx-test
nginx-test: ## Render nginx.conf with sample sites and check headers, limits and site validation
	ansible-playbook tests/nginx-template-test.yml

.PHONY: web-services-test
web-services-test: ## Check that one service entry creates its DNS record and NGINX site
	ANSIBLE_FILTER_PLUGINS=ansible/playbooks/filter_plugins ansible-playbook tests/web-services-test.yml

.PHONY: acme-secret-test
acme-secret-test: ## Check that make acme-secret only copies the token
	bash tests/acme-secret-tags-test.sh

.PHONY: prometheus-test
prometheus-test: ## Check the alert rules and run their unit tests with promtool (local or in Docker)
	bash tests/prometheus/run.sh

.PHONY: secrets-scan
secrets-scan: ## Look for secrets in every commit of the current branch (needs gitleaks)
	gitleaks git --no-banner --redact --verbose --log-opts="--diff-merges=first-parent HEAD" .

# Uses the checks built into the pinned Trivy version, so results change only with an upgrade.
.PHONY: misconfig-scan
misconfig-scan: ## Look for insecure Terraform and Kubernetes settings (needs trivy)
	trivy config --skip-check-update --severity HIGH,CRITICAL --exit-code 1 --ignorefile .trivyignore.yaml \
	  --skip-dirs '**/.terraform' --skip-dirs ansible/collections .

.PHONY: fmt
fmt: ## Format Terraform files
	terraform fmt -recursive terraform

.PHONY: fmt-check
fmt-check: ## Fail if Terraform files are not formatted
	terraform fmt -recursive -check -diff terraform

.PHONY: tf-validate
tf-validate: ## Validate every Terraform environment in an isolated copy (no backend, no credentials)
	@set -e; tmp="$$(mktemp -d)"; trap 'rm -rf "$$tmp"' EXIT; \
	for src in terraform/modules/*/*.tf terraform/environments/*/*.tf terraform/environments/*/.terraform.lock.hcl; do \
	  mkdir -p "$$tmp/$$(dirname "$$src")"; \
	  cp "$$src" "$$tmp/$$src"; \
	done; \
	for env in "$$tmp"/terraform/environments/*/; do \
	  echo "validate $${env#$$tmp/}"; \
	  terraform -chdir="$$env" init -backend=false -lockfile=readonly -input=false -no-color >/dev/null; \
	  terraform -chdir="$$env" validate -no-color; \
	done

.PHONY: tf-test
tf-test: ## Run the Terraform tests in an isolated copy with a mocked provider (no tfvars, no state)
	@set -e; tmp="$$(mktemp -d)"; mkdir "$$tmp/plugins"; export TF_PLUGIN_CACHE_DIR="$$tmp/plugins"; \
	for src in terraform/modules/*/*.tf terraform/environments/*/*.tf terraform/environments/*/.terraform.lock.hcl \
	  terraform/*/*/tests/*.tftest.hcl; do \
	  mkdir -p "$$tmp/$$(dirname "$$src")"; \
	  cp "$$src" "$$tmp/$$src"; \
	done; \
	for module in "$$tmp"/terraform/modules/*/; do \
	  cp terraform/environments/prod/.terraform.lock.hcl "$$module"; \
	done; \
	for dir in "$$tmp"/terraform/modules/*/ "$$tmp"/terraform/environments/*/; do \
	  echo "test $${dir#$$tmp/}"; \
	  terraform -chdir="$$dir" init -backend=false -lockfile=readonly -input=false -no-color >/dev/null; \
	  terraform -chdir="$$dir" test -no-color; \
	done

.PHONY: ansible-syntax
ansible-syntax: ## Syntax-check every playbook against the example inventory
	@set -e; cd $(ANSIBLE_DIR); for inventory in inventories/*/hosts.example.yml; do \
	  for pb in playbooks/*.yml; do \
	    ansible-playbook -i "$$inventory" "$$pb" --syntax-check; \
	  done; \
	done

# Pinned tool and schemas. CustomResourceDefinition has no published schema.
KUBECONFORM := docker run --rm -i ghcr.io/yannh/kubeconform:v0.8.0@sha256:faffaf43f95aa6425306e1ab8d6fcad72acb9049158f38e574c085ea1ec0f64e \
	-strict -summary -kubernetes-version 1.37.0 -skip CustomResourceDefinition \
	-schema-location 'https://raw.githubusercontent.com/yannh/kubernetes-json-schema/d1c4696e4196b30341bd6831f1eaead0585ce936/{{.NormalizedKubernetesVersion}}-standalone{{.StrictSuffix}}/{{.ResourceKind}}{{.KindSuffix}}.json' \
	-schema-location 'https://raw.githubusercontent.com/datreeio/CRDs-catalog/949aa8790a8382b195262b7b0655f7c91989fb62/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json'

.PHONY: k8s-validate
k8s-validate: ## Build the Kubernetes manifests and check them against schemas (needs kubectl, Docker and Internet)
	@set -eo pipefail; for dir in platform/argocd platform/traefik platform/traefik-prod \
	  apps/envelopr/overlays/staging apps/envelopr/overlays/prod apps/envelopr/overlays/prod-two-workers; do \
	  echo "validate kubernetes/$$dir"; \
	  kubectl kustomize "kubernetes/$$dir" | $(KUBECONFORM); \
	done
	@echo "validate kubernetes/argocd"; $(KUBECONFORM) < kubernetes/argocd/apps.example.yaml

# --- Kubernetes (needs a kubeconfig of the cluster) -----------------------------

.PHONY: staging-secret
staging-secret: ## Create the staging Secret from 1Password in the cluster of K8S_KUBECONFIG
	@command -v op >/dev/null || { echo "Install the 1Password CLI (op) first."; exit 1; }
	@K8S_KUBECONFIG="$(K8S_KUBECONFIG)" bash kubernetes/apps/envelopr/create-secret.sh

# --- Role tests in containers (needs Docker and Internet access) ---------------

.PHONY: molecule
molecule: ## Run the roles in Rocky Linux containers, one with SCENARIO=bind or all
	@command -v molecule >/dev/null || { echo "Run: pip install -r ansible/molecule/requirements.txt"; exit 1; }
	cd $(ANSIBLE_DIR) && molecule --base-config molecule/base.yml test $(if $(SCENARIO),--scenario-name $(SCENARIO),--all)

# --- Terraform workflow (needs PROXMOX_VE_* in the environment) ----------------

# Resolve 1Password references only for commands that contact Proxmox.
define run_with_token
	@set -- terraform -chdir=$(TF_DIR) $(1); \
	if [[ "$${PROXMOX_VE_API_TOKEN:-}" == op://* ]]; then \
	  exec op run -- "$$@"; \
	fi; \
	exec "$$@"
endef

.PHONY: init
init: ## terraform init for ENV
	terraform -chdir=$(TF_DIR) init

.PHONY: plan
plan: ## Save a plan for ENV and record the checksum of its sources
	@test -f $(TF_DIR)/terraform.tfvars || { echo "Missing $(TF_DIR)/terraform.tfvars"; exit 1; }
	@rm -f $(TF_PLAN_SUM)
	$(call run_with_token,plan -out=.tfplan)
	@set -o pipefail; $(tf_sources_sum) > $(TF_PLAN_SUM)

.PHONY: apply
apply: ## Apply the saved plan, only if no Terraform source changed since `make plan`
	@test -f $(TF_PLAN) || { echo "No saved plan. Run: make plan ENV=$(ENV)"; exit 1; }
	@set -eo pipefail; current="$$( $(tf_sources_sum) )"; \
	test -s $(TF_PLAN_SUM) && test "$$current" = "$$(cat $(TF_PLAN_SUM))" \
	  || { echo "Terraform sources changed after the plan was saved. Run make plan again."; exit 1; }
	$(call run_with_token,apply .tfplan)
	@rm -f $(TF_PLAN) $(TF_PLAN_SUM)

# --- Ansible workflow ----------------------------------------------------------

.PHONY: deps
deps: ## Install pinned Ansible collections in the repo, where ansible-lint can find them
	cd $(ANSIBLE_DIR) && ansible-galaxy collection install --force -r requirements.yml

.PHONY: site
site: ## Configure managed hosts in ENV using its private inventory
	@test -f $(ANSIBLE_DIR)/$(INVENTORY) || { echo "Missing $(INVENTORY)"; exit 1; }
	@set -e; vms="$$(terraform -chdir=$(TF_DIR) output -json vms)"; \
	cd $(ANSIBLE_DIR) && TF_MANAGED_VMS="$$vms" ansible-playbook -i $(INVENTORY) $(SITE_OPTIONS) playbooks/site.yml

.PHONY: acme-secret
acme-secret: ## Copy only the Cloudflare token for Certbot from 1Password to HOST
	@[[ "$$HOST" =~ ^[a-z][a-z0-9-]*-[0-9]{2}$$ ]] || { echo "Specify HOST=role-01"; exit 1; }
	@command -v op >/dev/null || { echo "Install the 1Password CLI (op) first."; exit 1; }
	@$(MAKE) site SITE_OPTIONS="--tags acme_secret --limit $$HOST"

.PHONY: grafana-secret
grafana-secret: ## Copy only the Grafana admin password from 1Password to HOST
	@[[ "$$HOST" =~ ^[a-z][a-z0-9-]*-[0-9]{2}$$ ]] || { echo "Specify HOST=role-01"; exit 1; }
	@command -v op >/dev/null || { echo "Install the 1Password CLI (op) first."; exit 1; }
	@$(MAKE) site SITE_OPTIONS="--tags grafana_secret --limit $$HOST"

.PHONY: alertmanager-secret
alertmanager-secret: ## Copy only the Telegram bot token from 1Password to HOST
	@[[ "$$HOST" =~ ^[a-z][a-z0-9-]*-[0-9]{2}$$ ]] || { echo "Specify HOST=role-01"; exit 1; }
	@command -v op >/dev/null || { echo "Install the 1Password CLI (op) first."; exit 1; }
	@$(MAKE) site SITE_OPTIONS="--tags alertmanager_secret --limit $$HOST"

.PHONY: offsite-secret
offsite-secret: ## Copy only the storage key and password of the off-site backup from 1Password to HOST
	@[[ "$$HOST" =~ ^[a-z][a-z0-9-]*-[0-9]{2}$$ ]] || { echo "Specify HOST=role-01"; exit 1; }
	@command -v op >/dev/null || { echo "Install the 1Password CLI (op) first."; exit 1; }
	@$(MAKE) site SITE_OPTIONS="--tags offsite_secret --limit $$HOST"

.PHONY: db-secret
db-secret: ## Set the application passwords from 1Password in PostgreSQL on HOST
	@[[ "$$HOST" =~ ^[a-z][a-z0-9-]*-[0-9]{2}$$ ]] || { echo "Specify HOST=role-01"; exit 1; }
	@command -v op >/dev/null || { echo "Install the 1Password CLI (op) first."; exit 1; }
	@$(MAKE) site SITE_OPTIONS="--tags db_secret --limit $$HOST"

.PHONY: console
console: ## Sync console passwords from 1Password for HOST (ROOT=1 includes root)
	@[[ "$$HOST" =~ ^[a-z][a-z0-9-]*-[0-9]{2}$$ && "$$ROOT" =~ ^[01]$$ && "$$CHECK" =~ ^[01]$$ ]] || \
	{ echo "Specify HOST=role-01 and use 0 or 1 for ROOT and CHECK"; exit 1; }
	@command -v op >/dev/null || { echo "Install the 1Password CLI (op) first."; exit 1; }
	@$(MAKE) site SITE_OPTIONS="--tags console --limit $$HOST $(if $(filter 1,$(CHECK)),--check)"
