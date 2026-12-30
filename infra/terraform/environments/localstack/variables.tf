variable "aws_region" {
  description = "Emulated AWS region in LocalStack."
  type        = string
  default     = "us-east-1"
}

variable "localstack_endpoint" {
  description = "HTTP endpoint for the ephemeral LocalStack container."
  type        = string
  default     = "http://localhost:4566"
}

variable "name_prefix" {
  description = "Resource naming prefix for local testing."
  type        = string
  default     = "ratelimit-local"
}
