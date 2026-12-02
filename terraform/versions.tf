# versions.tf
# Which Terraform and provider versions this code needs, where state is kept,
# and the AWS provider settings shared by every resource.

terraform {
  # 1.10+ can lock state with a lock file inside the S3 bucket (no DynamoDB table needed).
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    # Used once in security.tf to read GitHub's published webhook IP ranges.
    http = {
      source  = "hashicorp/http"
      version = "~> 3.4"
    }
  }

  # Remote state in S3. The details (bucket, key, region, locking) are in backend.hcl
  # and passed with: terraform init -backend-config=backend.hcl
  backend "s3" {}
}

provider "aws" {
  region = var.region

  # Added to every resource that supports tags, so leftovers are easy to find
  # (search for Project=capstone) and costs can be grouped.
  default_tags {
    tags = {
      Project   = var.project
      ManagedBy = "terraform"
    }
  }
}
