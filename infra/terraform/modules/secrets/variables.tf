variable "name_prefix" {
  description = "Path prefix for managed Secrets Manager entries."
  type        = string
}

variable "environment" {
  description = "Target environment name."
  type        = string
}

variable "kms_key_arn" {
  description = "KMS key ARN used to encrypt secrets at rest."
  type        = string
}

variable "secret_names" {
  description = "List of logical secret suffixes to provision."
  type        = list(string)
  default     = ["redis-auth", "grafana-admin"]
}

variable "recovery_window_in_days" {
  description = "Days before deleted secrets are permanently purged."
  type        = number
  default     = 7
}

variable "tags" {
  description = "Common resource tags."
  type        = map(string)
  default     = {}
}
