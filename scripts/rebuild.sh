#!/usr/bin/env bash
# rebuild.sh: build the whole environment from the repository, with no manual steps.
#   1. Terraform creates the AWS resources (state in S3)
#   2. the Ansible inventory is generated from the Terraform output
#   3. Ansible configures the host: hardening, Docker, Jenkins (JCasC), SonarQube (API),
#      k3s, monitoring, health check, and points the GitHub webhook at the new IP
#   4. Jenkins indexes the repository and builds main, which deploys the app
#
# Needs: AWS credentials for the "capstone" profile (aws login --remote --profile capstone)
#        and a GitHub token in GITHUB_PAT (read it with: read -rsp "GitHub token: " GITHUB_PAT; export GITHUB_PAT)
set -euo pipefail

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
export AWS_PROFILE="${AWS_PROFILE:-capstone}"
start=$(date +%s)
log() { echo "[$(date +%T)] $*"; }

: "${GITHUB_PAT:?Set GITHUB_PAT first (read -rsp \"GitHub token: \" GITHUB_PAT; export GITHUB_PAT)}"
aws sts get-caller-identity >/dev/null || { echo "AWS session expired: aws login --remote --profile capstone"; exit 1; }

log "1/4 Terraform apply"
terraform -chdir="$repo_root/terraform" init -input=false -backend-config=backend.hcl >/dev/null
terraform -chdir="$repo_root/terraform" apply -input=false -auto-approve

log "2/4 Ansible inventory from the Terraform output"
"$repo_root/scripts/gen-inventory.sh"
ip="$(terraform -chdir="$repo_root/terraform" output -raw public_ip)"
ssh-keygen -R "$ip" >/dev/null 2>&1 || true   # a rebuilt host has a new SSH host key

log "3/4 Ansible (first run configures everything)"
cd "$repo_root/ansible"
ansible-playbook site.yml

log "3/4 Ansible again (must report changed=0)"
ansible-playbook site.yml | tail -3

log "4/4 Jenkins indexes the repository and builds main; waiting for the app to answer"
for i in $(seq 1 60); do   # up to 20 minutes: first build downloads Maven deps and the Trivy DB
  curl -sf -m 5 "http://${ip}/api/info" >/dev/null && break
  sleep 20
done
log "Rebuild finished in $(( ($(date +%s) - start) / 60 )) minutes. App: http://${ip}/api/info"

log "Status check of every service"
"$repo_root/scripts/verify.sh" "$ip"
