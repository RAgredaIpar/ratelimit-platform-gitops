resource "aws_secretsmanager_secret" "platform" {
  for_each                = toset(var.secret_names)
  name                    = "${var.name_prefix}/${each.key}"
  description             = "Managed platform secret for ${each.key} (${var.environment})"
  kms_key_id              = var.kms_key_arn
  recovery_window_in_days = var.recovery_window_in_days
  tags                    = merge(var.tags, { SecretKey = each.key })
}
