#!/usr/bin/env bash
# teardown.sh: destroy everything Terraform created and prove nothing is left.
# The Terraform state bucket is NOT managed by Terraform, so it survives on purpose.
set -euo pipefail

repo_root="$(cd "$(dirname "$0")/.." && pwd)"
export AWS_PROFILE="${AWS_PROFILE:-capstone}"
aws sts get-caller-identity >/dev/null || { echo "AWS session expired: aws login --remote --profile capstone"; exit 1; }

terraform -chdir="$repo_root/terraform" destroy -input=false -auto-approve

echo "--- Terraform state entries (expect 0):"
terraform -chdir="$repo_root/terraform" state list | wc -l

echo "--- Resources still tagged Project=capstone (expect only the state bucket):"
aws resourcegroupstaggingapi get-resources --tag-filters Key=Project,Values=capstone \
  --query 'ResourceTagMappingList[].ResourceARN' --output text | tr '\t' '\n'

echo "--- Running or stopped capstone instances (expect none):"
aws ec2 describe-instances --filters Name=tag:Project,Values=capstone \
  Name=instance-state-name,Values=pending,running,stopping,stopped \
  --query 'Reservations[].Instances[].InstanceId' --output text
