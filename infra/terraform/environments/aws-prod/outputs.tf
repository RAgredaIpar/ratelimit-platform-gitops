output "observability_kms_key_arn" {
  description = "KMS key ARN used for observability buckets and secrets."
  value       = module.observability_storage.kms_key_arn
}

output "telemetry_bucket_ids" {
  description = "Provisioned S3 bucket names for Loki and Tempo."
  value       = module.observability_storage.bucket_ids
}

output "managed_secret_arns" {
  description = "Provisioned AWS Secrets Manager ARNs."
  value       = module.secrets.secret_arns
}
