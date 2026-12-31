data "aws_caller_identity" "current" {}

data "aws_iam_policy_document" "observability_kms" {
  #checkov:skip=CKV_AWS_109:AWS KMS key policy requires root account kms:* delegation to avoid unmanageable keys
  #checkov:skip=CKV_AWS_111:AWS KMS key policy requires root account kms:* write permissions scoped to this key
  #checkov:skip=CKV_AWS_356:AWS KMS key policies evaluate "*" strictly against the attached key ARN
  statement {
    sid       = "EnableRootAccountPermissions"
    effect    = "Allow"
    actions   = ["kms:*"]
    resources = ["*"]

    principals {
      type        = "AWS"
      identifiers = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"]
    }
  }
}

resource "aws_kms_key" "observability" {
  description             = "KMS key encrypting Loki and Tempo object storage buckets for ${var.environment}"
  deletion_window_in_days = 7
  enable_key_rotation     = true
  policy                  = data.aws_iam_policy_document.observability_kms.json
  tags                    = var.tags
}

resource "aws_kms_alias" "observability" {
  name          = "alias/${var.name_prefix}-observability"
  target_key_id = aws_kms_key.observability.key_id
}

resource "aws_s3_bucket" "telemetry" {
  for_each      = toset(var.bucket_names)
  bucket        = "${var.name_prefix}-${each.key}"
  force_destroy = var.force_destroy
  tags          = merge(var.tags, { Component = each.key })
}

resource "aws_s3_bucket_ownership_controls" "telemetry" {
  for_each = toset(var.bucket_names)
  bucket   = aws_s3_bucket.telemetry[each.key].id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_public_access_block" "telemetry" {
  for_each                = toset(var.bucket_names)
  bucket                  = aws_s3_bucket.telemetry[each.key].id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "telemetry" {
  for_each = toset(var.bucket_names)
  bucket   = aws_s3_bucket.telemetry[each.key].id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "telemetry" {
  for_each = toset(var.bucket_names)
  bucket   = aws_s3_bucket.telemetry[each.key].id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm     = "aws:kms"
      kms_master_key_id = aws_kms_key.observability.arn
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "telemetry" {
  for_each = toset(var.bucket_names)
  bucket   = aws_s3_bucket.telemetry[each.key].id

  rule {
    id     = "expire-old-telemetry"
    status = "Enabled"

    filter {
      prefix = ""
    }

    expiration {
      days = var.retention_days
    }

    noncurrent_version_expiration {
      noncurrent_days = 7
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}
