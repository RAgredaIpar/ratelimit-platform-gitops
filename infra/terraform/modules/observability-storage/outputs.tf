output "kms_key_arn" {
  description = "ARN of the KMS key encrypting observability buckets."
  value       = aws_kms_key.observability.arn
}

output "bucket_ids" {
  description = "Map of logical bucket suffix to created S3 bucket name."
  value       = { for k, b in aws_s3_bucket.telemetry : k => b.id }
}

output "bucket_arns" {
  description = "Map of logical bucket suffix to created S3 bucket ARN."
  value       = { for k, b in aws_s3_bucket.telemetry : k => b.arn }
}
