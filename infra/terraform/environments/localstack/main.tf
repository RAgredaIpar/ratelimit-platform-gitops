locals {
  common_tags = {
    Project     = "ratelimit-platform-gitops"
    Environment = "localstack"
    ManagedBy   = "terraform"
  }
}

module "observability_storage" {
  source         = "../../modules/observability-storage"
  name_prefix    = var.name_prefix
  environment    = "localstack"
  bucket_names   = ["loki-chunks", "tempo-traces"]
  retention_days = 7
  force_destroy  = true
  tags           = local.common_tags
}

module "secrets" {
  source                  = "../../modules/secrets"
  name_prefix             = var.name_prefix
  environment             = "localstack"
  kms_key_arn             = module.observability_storage.kms_key_arn
  secret_names            = ["redis-auth", "grafana-admin"]
  recovery_window_in_days = 0
  tags                    = local.common_tags
}
