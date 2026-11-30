terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
    }
  }
}

# Terraform creates the secret EMPTY (no version). Real values are set out of band with
# scripts/upsert-secrets.*, so they never enter Terraform state. Terraform must not own a
# secret version: Secrets Manager prunes old versions, and a pruned version would make
# Terraform re-create it and overwrite the live value.
resource "aws_secretsmanager_secret" "this" {
  for_each                = toset(var.secret_names)
  name                    = "${var.prefix}/${each.value}"
  recovery_window_in_days = 7
  tags                    = var.tags
}

