# security.tf
# The firewall (security group) of the EC2 host. Inbound traffic is denied unless a
# rule allows it:
#   - admin ports (SSH, HTTP, Grafana, Jenkins, SonarQube, Prometheus): only my IP
#   - Jenkins 8080: also GitHub's webhook servers, so a push can trigger a build

# GitHub publishes the IP ranges its webhooks come from at https://api.github.com/meta.
# Reading them at plan time keeps the list current instead of hard-coding it.
data "http" "github_meta" {
  url = "https://api.github.com/meta"

  request_headers = {
    Accept = "application/json"
  }
}

locals {
  # Only the IPv4 ranges from the "hooks" list (security group rules here are IPv4).
  github_hook_cidrs = [
    for cidr in jsondecode(data.http.github_meta.response_body).hooks : cidr
    if !strcontains(cidr, ":")
  ]
}

resource "aws_security_group" "host" {
  name        = "${var.project}-host-sg"
  description = "Capstone host - admin ports from my IP, Jenkins webhook from GitHub"
  vpc_id      = aws_vpc.main.id

  tags = { Name = "${var.project}-host-sg" }
}

# One rule per admin port, all from my IP only.
resource "aws_vpc_security_group_ingress_rule" "admin" {
  for_each = toset([for p in var.admin_ports : tostring(p)])

  security_group_id = aws_security_group.host.id
  description       = "Admin port ${each.value} from my IP"
  cidr_ipv4         = var.my_ip_cidr
  ip_protocol       = "tcp"
  from_port         = tonumber(each.value)
  to_port           = tonumber(each.value)
}

# Jenkins 8080 from each GitHub webhook range.
resource "aws_vpc_security_group_ingress_rule" "github_webhook" {
  for_each = toset(local.github_hook_cidrs)

  security_group_id = aws_security_group.host.id
  description       = "Jenkins webhook from GitHub"
  cidr_ipv4         = each.value
  ip_protocol       = "tcp"
  from_port         = 8080
  to_port           = 8080
}

# Outbound: allow everything (package installs, ECR pulls, GitHub, Maven Central).
resource "aws_vpc_security_group_egress_rule" "all" {
  security_group_id = aws_security_group.host.id
  description       = "All outbound traffic"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}
