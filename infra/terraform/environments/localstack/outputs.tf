output "observability_kms_key_arn" {
  description = "KMS key ARN created in LocalStack."
  value       = module.observability_storage.kms_key_arn
}

output "telemetry_bucket_ids" {
  description = "S3 buckets created in LocalStack for Loki and Tempo."
  value       = module.observability_storage.bucket_ids
}

output "managed_secret_arns" {
  description = "Secrets Manager entries created in LocalStack."
  value       = module.secrets.secret_arns
}
