# variables.tf
# Every value that could change between environments lives here instead of being
# hard-coded in the resources. Personal values (your IP) go in terraform.tfvars,
# which is git-ignored; terraform.tfvars.example shows the format.

variable "region" {
  description = "AWS region for every resource"
  type        = string
  default     = "ap-southeast-2"
}

variable "project" {
  description = "Name prefix and Project tag for every resource"
  type        = string
  default     = "capstone"
}

variable "my_ip_cidr" {
  description = "Your public IP as a /32, for example 203.0.113.10/32. Admin ports are open only to this."
  type        = string
}

variable "vpc_cidr" {
  description = "Address range of the VPC"
  type        = string
  default     = "10.20.0.0/16"
}

variable "public_subnet_cidr" {
  description = "Address range of the single public subnet (must be inside vpc_cidr)"
  type        = string
  default     = "10.20.1.0/24"
}

variable "instance_type" {
  # The brief suggests t3.large, but this account is on the AWS Free plan, which only
  # allows free-tier-eligible types. m7i-flex.large has the same 2 vCPU / 8 GB.
  description = "EC2 size. Needs 2 vCPU / 8 GB for Jenkins + SonarQube + k3s + monitoring"
  type        = string
  default     = "m7i-flex.large"
}

variable "root_volume_gb" {
  description = "Size of the EC2 root disk in GB"
  type        = number
  default     = 30
}

variable "ssh_public_key_path" {
  description = "Public half of the SSH key Ansible uses; the private half never leaves the laptop"
  type        = string
  default     = "~/.ssh/capstone.pub"
}

variable "ecr_repo_name" {
  description = "Name of the ECR repository for the application image"
  type        = string
  default     = "taskboard"
}

variable "admin_ports" {
  description = "Ports opened to my_ip_cidr only: SSH, HTTP (ingress), Grafana, Jenkins, SonarQube, Prometheus"
  type        = list(number)
  default     = [22, 80, 3000, 8080, 9000, 9090]
}

variable "ecr_images_to_keep" {
  description = "ECR lifecycle rule keeps only this many images"
  type        = number
  default     = 15
}
