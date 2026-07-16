SHELL := /bin/bash

TF_DIR       := terraform
ANSIBLE_DIR  := ansible
INVENTORY    := $(ANSIBLE_DIR)/inventory/hosts.ini

SSH_USER     ?= ubuntu
SSH_KEY      ?= ~/.ssh/slurm-lab
SSH_OPTS     := -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -i $(SSH_KEY) -J oem.saga.org

# node to ssh into for `make ssh` — override with `make ssh NODE=master`
NODE         ?= login
# used by `make ssh-worker` / `make ssh NODE=worker N=2`
N            ?= 1

TF_AUTO_APPROVE ?= true
TF_APPLY_FLAGS  :=
TF_DESTROY_FLAGS :=
ifeq ($(TF_AUTO_APPROVE),true)
TF_APPLY_FLAGS   += -auto-approve
TF_DESTROY_FLAGS += -auto-approve
endif

.DEFAULT_GOAL := help

.PHONY: help init plan apply destroy cluster ssh ssh-master ssh-login ssh-worker \
        status inventory galaxy clean check-tfvars

help: ## Show this help
	@echo "slurm-lab — available targets:"
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | sort | \
		awk 'BEGIN {FS = ":.*?## "}; {printf "  \033[36m%-15s\033[0m %s\n", $$1, $$2}'

check-tfvars: ## Warn if terraform.tfvars hasn't been created yet
	@if [ ! -f $(TF_DIR)/terraform.tfvars ]; then \
		echo "!! $(TF_DIR)/terraform.tfvars not found."; \
		echo "   cp $(TF_DIR)/terraform.tfvars.example $(TF_DIR)/terraform.tfvars and edit it first."; \
		exit 1; \
	fi

## --- Terraform ---

init: check-tfvars ## terraform init
	cd $(TF_DIR) && terraform init

plan: check-tfvars ## terraform plan
	cd $(TF_DIR) && terraform plan

apply: check-tfvars ## terraform apply (also regenerates ansible/inventory/hosts.ini)
	cd $(TF_DIR) && terraform apply $(TF_APPLY_FLAGS)
	@echo ">> inventory written to $(INVENTORY)"

destroy: ## terraform destroy — tears down all VMs, volumes, and the network
	cd $(TF_DIR) && terraform destroy $(TF_DESTROY_FLAGS)
	@rm -f $(INVENTORY)
	@echo ">> cluster destroyed, local inventory removed"

## --- Ansible ---

galaxy: ## Install required Ansible collections (ansible.posix, community.mysql, community.general)
	cd $(ANSIBLE_DIR) && ansible-galaxy collection install -r requirements.yml

cluster: galaxy ## Configure the cluster with Ansible (run after `make apply`)
	@if [ ! -f $(INVENTORY) ]; then \
		echo "!! $(INVENTORY) not found. Run 'make apply' first."; \
		exit 1; \
	fi
	cd $(ANSIBLE_DIR) && ansible-playbook -i inventory/hosts.ini site.yml

## --- Access ---

ssh: ## SSH into a node: make ssh NODE=login|master|worker [N=1-4]
	@case "$(NODE)" in \
		master) ip=$$(cd $(TF_DIR) && terraform output -raw slurmctld_ip) ;; \
		login)  ip=$$(cd $(TF_DIR) && terraform output -raw login_ip) ;; \
		worker) ip=$$(cd $(TF_DIR) && terraform output -json worker_ips | python3 -c "import sys,json; print(json.load(sys.stdin)['worker$(N)'])") ;; \
		*) echo "Unknown NODE=$(NODE). Use master, login, or worker."; exit 1 ;; \
	esac; \
	echo ">> ssh $(SSH_USER)@$$ip ($(NODE))"; \
	ssh $(SSH_OPTS) $(SSH_USER)@$$ip

ssh-master: ## SSH into the slurmctld/slurmdbd node
	@$(MAKE) --no-print-directory ssh NODE=master

ssh-login: ## SSH into the login node
	@$(MAKE) --no-print-directory ssh NODE=login

ssh-worker: ## SSH into a worker node (make ssh-worker N=2)
	@$(MAKE) --no-print-directory ssh NODE=worker N=$(N)

## --- Convenience ---

status: ## Quick sinfo/squeue check from the login node
	@ip=$$(cd $(TF_DIR) && terraform output -raw login_ip); \
	ssh $(SSH_OPTS) $(SSH_USER)@$$ip 'sinfo && echo && squeue'

inventory: ## Print the current Ansible inventory
	@cat $(INVENTORY) 2>/dev/null || echo "No inventory yet — run 'make apply' first."

clean: ## Remove local Terraform/Ansible generated state (does NOT touch remote VMs)
	rm -rf $(TF_DIR)/.terraform $(TF_DIR)/terraform.tfstate* $(INVENTORY)
