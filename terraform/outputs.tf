# outputs.tf
# Values printed after apply (and any time with "terraform output"). Ansible,
# Jenkins and you use these instead of copying IDs from the console.

output "instance_id" {
  value = aws_instance.host.id
}

output "public_ip" {
  description = "Elastic IP of the host"
  value       = aws_eip.host.public_ip
}

output "ssh_command" {
  value = "ssh -i ~/.ssh/capstone ubuntu@${aws_eip.host.public_ip}"
}

output "jenkins_url" {
  value = "http://${aws_eip.host.public_ip}:8080"
}

output "github_webhook_url" {
  value = "http://${aws_eip.host.public_ip}:8080/github-webhook/"
}

output "sonarqube_url" {
  value = "http://${aws_eip.host.public_ip}:9000"
}

output "grafana_url" {
  value = "http://${aws_eip.host.public_ip}:3000"
}

output "app_url" {
  value = "http://${aws_eip.host.public_ip}/api/info"
}

output "ecr_repository_url" {
  value = aws_ecr_repository.app.repository_url
}

output "artifacts_bucket" {
  value = aws_s3_bucket.artifacts.bucket
}

output "ami_id" {
  value = aws_instance.host.ami
}

output "github_hook_cidrs" {
  description = "GitHub webhook ranges allowed to reach Jenkins"
  value       = local.github_hook_cidrs
}
