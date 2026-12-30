variable "name_prefix" {
  description = "Prefix applied to KMS aliases and S3 bucket names."
  type        = string
}

variable "environment" {
  description = "Target environment name (e.g., prod, localstack)."
  type        = string
}

variable "bucket_names" {
  description = "Logical suffixes for telemetry buckets (e.g., loki-chunks, tempo-traces)."
  type        = list(string)
  default     = ["loki-chunks", "tempo-traces"]
}

variable "retention_days" {
  description = "Number of days before telemetry objects expire."
  type        = number
  default     = 30
}

variable "force_destroy" {
  description = "Allow destroying non-empty buckets (enable only for ephemeral local environments)."
  type        = bool
  default     = false
}

variable "tags" {
  description = "Common tags applied to created resources."
  type        = map(string)
  default     = {}
}
