SHELL := bash
.SHELLFLAGS := -euo pipefail -c
.DEFAULT_GOAL := help

TF     := terraform -chdir=infra
OP_RUN := op run --env-file infra/op.env --
TEST   := TF_DATA_DIR=.terraform-test $(TF)

.PHONY: help init test import plan apply probe

help: ## list the targets
	@grep -E '^[a-z-]+:.*## ' $(MAKEFILE_LIST) | awk -F ':.*## ' '{printf "  %-8s %s\n", $$1, $$2}'

init: ## install the git hooks, the provider and the R2 backend, once per clone
	prek install --prepare-hooks
	$(OP_RUN) $(TF) init -input=false -lockfile=readonly

test: ## check formatting, then test the Terraform and the Worker; needs no credentials
	terraform fmt -check -recursive infra
	$(TEST) init -backend=false -input=false -lockfile=readonly >/dev/null
	$(TEST) validate
	$(TEST) test
	node --test "edge/*.test.js"

import: ## write infra/imports.tf so the next apply adopts the records the zone already holds
	tmp=$$(mktemp) && $(OP_RUN) scripts/import.sh > "$$tmp" && mv "$$tmp" infra/imports.tf && cat infra/imports.tf

plan: ## show what apply would change
	$(OP_RUN) scripts/terraform.sh plan -input=false

apply: ## apply the plan you confirm; the R2 lock keeps a second run out meanwhile
	$(OP_RUN) scripts/terraform.sh apply

probe: ## check the live setup the way a sending server sees it
	scripts/probe.sh
