# iam.tf
# An IAM role for the EC2 instance, so software on it (Jenkins, k3s) can push and pull
# ECR images and use the artifacts bucket WITHOUT any access keys stored on the server.
# The instance profile is the "holder" that attaches the role to the instance; programs
# on the instance get short-lived credentials for it from the metadata service.

data "aws_caller_identity" "current" {}

# Trust policy: WHO may use the role. Only the EC2 service.
data "aws_iam_policy_document" "ec2_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "host" {
  name               = "${var.project}-ec2-role"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

# Permission policy: WHAT the role may do. Least privilege:
#   - get an ECR login token (this action cannot be limited to one repository)
#   - push and pull only the taskboard repository
#   - read and write only the artifacts bucket
data "aws_iam_policy_document" "host" {
  statement {
    sid       = "EcrLogin"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  statement {
    sid = "EcrPushPullAppRepo"
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:BatchGetImage",
      "ecr:GetDownloadUrlForLayer",
      "ecr:InitiateLayerUpload",
      "ecr:UploadLayerPart",
      "ecr:CompleteLayerUpload",
      "ecr:PutImage",
      "ecr:DescribeImages",
      "ecr:DescribeRepositories",
      "ecr:ListImages",
      "ecr:DescribeImageScanFindings",
    ]
    resources = [aws_ecr_repository.app.arn]
  }

  statement {
    sid       = "ArtifactsBucketList"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.artifacts.arn]
  }

  statement {
    sid       = "ArtifactsBucketObjects"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["${aws_s3_bucket.artifacts.arn}/*"]
  }
}

resource "aws_iam_role_policy" "host" {
  name   = "${var.project}-ec2-policy"
  role   = aws_iam_role.host.id
  policy = data.aws_iam_policy_document.host.json
}

resource "aws_iam_instance_profile" "host" {
  name = "${var.project}-ec2-profile"
  role = aws_iam_role.host.name
}
