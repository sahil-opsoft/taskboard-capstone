# storage.tf
# ECR repository for the application image, and an S3 bucket for build artifacts.
# Both are set up so "terraform destroy" removes them even when they are not empty.

resource "aws_ecr_repository" "app" {
  name                 = var.ecr_repo_name
  image_tag_mutability = "IMMUTABLE" # a pushed tag can never be overwritten
  force_delete         = true        # allow destroy even if images are still inside

  image_scanning_configuration {
    scan_on_push = true # ECR scans every pushed image for OS-package CVEs
  }
}

# Keep only the newest N images so storage cost cannot grow forever.
resource "aws_ecr_lifecycle_policy" "app" {
  repository = aws_ecr_repository.app.name

  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep only the newest ${var.ecr_images_to_keep} images"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = var.ecr_images_to_keep
      }
      action = { type = "expire" }
    }]
  })
}

# Account ID in the name makes it globally unique (S3 names are shared by all of AWS).
resource "aws_s3_bucket" "artifacts" {
  bucket        = "${var.project}-artifacts-${data.aws_caller_identity.current.account_id}"
  force_destroy = true # allow destroy even if objects are still inside
}

resource "aws_s3_bucket_public_access_block" "artifacts" {
  bucket                  = aws_s3_bucket.artifacts.id
  block_public_acls       = true
  ignore_public_acls      = true
  block_public_policy     = true
  restrict_public_buckets = true
}
