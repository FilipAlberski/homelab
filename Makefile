SHELL := /bin/bash
.SHELLFLAGS := -euo pipefail -c
.DEFAULT_GOAL := help

ENV ?= lab
TF_DIR := terraform/environments/$(ENV)
TF_PLAN := $(TF_DIR)/.tfplan
TF_PLAN_SUM := $(TF_DIR)/.tfplan.sources.sha256
ANSIBLE_DIR := ansible
EXAMPLE_INVENTORY := inventories/$(ENV)/hosts.example.yml

# Checksum of everything that shapes a plan. apply refuses a plan whose sources changed.
tf_sources_sum = find terraform -type f \( -name '*.tf' -o -name '*.tfvars' \) -not -path '*/.terraform/*' -print0 \
	| sort -z | xargs -0 shasum -a 256 | shasum -a 256 | cut -d' ' -f1

.PHONY: help
help: ## Show this help
	@awk 'BEGIN {FS = ":.*## "} /^[a-zA-Z_-]+:.*## / {printf "  \033[36m%-16s\033[0m %s\n", $$1, $$2}' $(MAKEFILE_LIST)

# --- Checks that need no infrastructure access --------------------------------

.PHONY: check
check: fmt-check tf-validate ansible-syntax ## Run every offline check

.PHONY: fmt
fmt: ## Format Terraform files
	terraform fmt -recursive terraform

.PHONY: fmt-check
fmt-check: ## Fail if Terraform files are not formatted
	terraform fmt -recursive -check -diff terraform

.PHONY: tf-validate
tf-validate: ## Validate every Terraform environment in an isolated copy (no backend, no credentials)
	@tmp="$$(mktemp -d)"; trap 'rm -rf "$$tmp"' EXIT; \
	cp -R terraform "$$tmp/"; \
	for env in "$$tmp"/terraform/environments/*/; do \
	  echo "validate $${env#$$tmp/}"; \
	  terraform -chdir="$$env" init -backend=false -input=false -no-color >/dev/null; \
	  terraform -chdir="$$env" validate -no-color; \
	done

.PHONY: ansible-syntax
ansible-syntax: ## Syntax-check every playbook against the example inventory
	@cd $(ANSIBLE_DIR) && for pb in playbooks/*.yml; do \
	  ansible-playbook -i $(EXAMPLE_INVENTORY) "$$pb" --syntax-check; \
	done

# --- Terraform workflow (needs PROXMOX_VE_* in the environment) ----------------

.PHONY: init
init: ## terraform init for ENV
	terraform -chdir=$(TF_DIR) init

.PHONY: plan
plan: ## Save a plan for ENV and record the checksum of its sources
	terraform -chdir=$(TF_DIR) plan -out=.tfplan
	@$(tf_sources_sum) > $(TF_PLAN_SUM)

.PHONY: apply
apply: ## Apply the saved plan, only if no Terraform source changed since `make plan`
	@test -f $(TF_PLAN) || { echo "No saved plan. Run: make plan ENV=$(ENV)"; exit 1; }
	@test "$$($(tf_sources_sum))" = "$$(cat $(TF_PLAN_SUM))" \
	  || { echo "Terraform sources changed after the plan was saved. Run make plan again."; exit 1; }
	terraform -chdir=$(TF_DIR) apply .tfplan
	@rm -f $(TF_PLAN) $(TF_PLAN_SUM)

# --- Ansible workflow ----------------------------------------------------------

.PHONY: deps
deps: ## Install pinned Ansible collections
	cd $(ANSIBLE_DIR) && ansible-galaxy collection install -r requirements.yml

.PHONY: site
site: ## Apply the baseline to every host in the real (git-ignored) inventory
	cd $(ANSIBLE_DIR) && ansible-playbook playbooks/site.yml
