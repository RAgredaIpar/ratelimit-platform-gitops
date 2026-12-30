locals {
  common_tags = {
    Project     = "ratelimit-platform-gitops"
    Environment = "prod"
    ManagedBy   = "terraform"
  }
}

module "observability_storage" {
  source         = "../../modules/observability-storage"
  name_prefix    = var.name_prefix
  environment    = "prod"
  bucket_names   = ["loki-chunks", "tempo-traces"]
  retention_days = var.retention_days
  force_destroy  = false
  tags           = local.common_tags
}

module "secrets" {
  source                  = "../../modules/secrets"
  name_prefix             = var.name_prefix
  environment             = "prod"
  kms_key_arn             = module.observability_storage.kms_key_arn
  secret_names            = ["redis-auth", "grafana-admin"]
  recovery_window_in_days = 30
  tags                    = local.common_tags
}
