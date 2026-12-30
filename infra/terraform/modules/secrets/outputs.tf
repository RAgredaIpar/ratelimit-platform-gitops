output "secret_arns" {
  description = "Map of logical secret name to Secrets Manager ARN."
  value       = { for k, s in aws_secretsmanager_secret.platform : k => s.arn }
}
