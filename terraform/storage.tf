# Registry, buckets and secret placeholders.

# ---------- ECR: tags are immutable (git SHA and semver), never "latest" ----------
resource "aws_ecr_repository" "app" {
  name                 = "${var.prefix}-campus-app"
  image_tag_mutability = "IMMUTABLE"
  force_delete         = true # so that terraform destroy works with images inside

  image_scanning_configuration {
    scan_on_push = true
  }
  encryption_configuration {
    encryption_type = "AES256"
  }
}

resource "aws_ecr_lifecycle_policy" "app" {
  repository = aws_ecr_repository.app.name
  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "keep the last 30 images"
      selection    = { tagStatus = "any", countType = "imageCountMoreThan", countNumber = 30 }
      action       = { type = "expire" }
    }]
  })
}

# ---------- S3 ----------
locals {
  buckets = {
    backups = "${var.prefix}-backups"
    files   = "${var.prefix}-files"
  }
}

# The Learner Lab has an explicit service-control-policy deny on s3:GetBucketObjectLockConfiguration,
# which the aws_s3_bucket resource calls after creation. So the buckets themselves are created
# (and deleted on destroy) through the AWS CLI; everything else about them stays in Terraform.
resource "terraform_data" "bucket" {
  for_each = local.buckets
  input    = each.value

  provisioner "local-exec" {
    command = "aws s3api create-bucket --bucket ${each.value} --region ${var.region}"
  }

  provisioner "local-exec" {
    when    = destroy
    command = "aws s3 rb s3://${self.input} --force"
  }
}

resource "aws_s3_bucket_public_access_block" "this" {
  for_each                = local.buckets
  bucket                  = each.value
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
  depends_on              = [terraform_data.bucket]
}

#trivy:ignore:AVD-AWS-0132 reason: SSE-S3 (AES256) is used; a customer-managed KMS key adds cost and is not needed here
resource "aws_s3_bucket_server_side_encryption_configuration" "this" {
  for_each = local.buckets
  bucket   = each.value
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
  depends_on = [terraform_data.bucket]
}

# Variant backup_retention_days: old backups expire by themselves.
resource "aws_s3_bucket_lifecycle_configuration" "backups" {
  bucket = local.buckets["backups"]
  rule {
    id     = "expire-old-backups"
    status = "Enabled"
    filter {}
    expiration {
      days = var.backup_retention_days
    }
    abort_incomplete_multipart_upload {
      days_after_initiation = 1
    }
  }
  depends_on = [terraform_data.bucket]
}

# ---------- Secrets: placeholders only; real values are set outside Terraform ----------
# ops/set-secrets.sh generates strong values and writes them to SSM.
locals {
  secret_names = [
    "secret_key",
    "mysql_root_password",
    "admin_password",
    "app_rw_password",
    "app_ro_password",
    "exporter_password",
    "clickhouse_password",
    "grafana_admin_password",
  ]
}

resource "aws_ssm_parameter" "secret" {
  for_each    = toset(local.secret_names)
  name        = "/${var.prefix}/${each.value}"
  description = "Set by ops/set-secrets.sh, not by Terraform"
  type        = "SecureString"
  value       = "PLACEHOLDER-set-outside-terraform"

  lifecycle {
    ignore_changes = [value]
  }
}

# k3s join token: random, generated here, read by the nodes through the instance role.
resource "random_password" "k3s_token" {
  length  = 48
  special = false
}

resource "aws_ssm_parameter" "k3s_token" {
  name  = "/${var.prefix}/k3s_token"
  type  = "SecureString"
  value = random_password.k3s_token.result
}
