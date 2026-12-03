# compute.tf
# The single EC2 host that will run Jenkins, SonarQube, k3s and monitoring.

# Latest Ubuntu 24.04 LTS image, looked up from Canonical's public SSM parameter
# instead of hard-coding an AMI ID (AMI IDs differ per region and change over time).
data "aws_ssm_parameter" "ubuntu" {
  name = "/aws/service/canonical/ubuntu/server/24.04/stable/current/amd64/hvm/ebs-gp3/ami-id"
}

# Uploads only the PUBLIC key. Ansible logs in with the matching private key.
resource "aws_key_pair" "host" {
  key_name   = "${var.project}-key"
  public_key = file(pathexpand(var.ssh_public_key_path))
}

resource "aws_instance" "host" {
  ami                    = data.aws_ssm_parameter.ubuntu.insecure_value
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.public.id
  vpc_security_group_ids = [aws_security_group.host.id]
  iam_instance_profile   = aws_iam_instance_profile.host.name
  key_name               = aws_key_pair.host.key_name

  # Burstable (t*) instances can bill extra for sustained CPU in "unlimited" mode.
  # "standard" caps the cost; builds just run slower when credits run out.
  # Non-burstable types (such as m7i-flex) have no CPU credits, so the block is
  # only added when the instance type starts with "t".
  dynamic "credit_specification" {
    for_each = startswith(var.instance_type, "t") ? [1] : []
    content {
      cpu_credits = "standard"
    }
  }

  # IMDSv2 only (session tokens). Hop limit 2 lets containers on the host
  # (Docker builds, k3s pods) reach the metadata service for the instance role.
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  root_block_device {
    volume_type = "gp3"
    volume_size = var.root_volume_gb
    encrypted   = true
  }

  tags = { Name = "${var.project}-host" }

  lifecycle {
    # Canonical publishes a new AMI every few weeks. Without this, the next plan
    # would want to REPLACE the running server just because a newer image exists.
    ignore_changes = [ami]
  }
}

# A fixed public IP that survives stop/start, so the GitHub webhook URL,
# the Ansible inventory and your bookmarks stay valid.
resource "aws_eip" "host" {
  domain   = "vpc"
  instance = aws_instance.host.id

  tags = { Name = "${var.project}-eip" }

  depends_on = [aws_internet_gateway.main]
}
