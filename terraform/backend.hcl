# backend.hcl
# Where Terraform stores its state. The bucket was created once by hand with the
# AWS CLI (versioning on, public access blocked) and is never destroyed by Terraform.

bucket       = "capstone-tfstate-124118675570"
key          = "taskboard/terraform.tfstate" # path of the state file inside the bucket
region       = "ap-southeast-2"
encrypt      = true # state is encrypted at rest in S3
use_lockfile = true # writes a .tflock object so two runs cannot change state at the same time
