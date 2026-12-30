variable "aws_region" {
  description = "AWS region for production platform resources."
  type        = string
  default     = "us-east-1"
}

variable "name_prefix" {
  description = "Resource naming prefix."
  type        = string
  default     = "ratelimit-prod"
}

variable "retention_days" {
  description = "Telemetry object retention window in days."
  type        = number
  default     = 90
}
