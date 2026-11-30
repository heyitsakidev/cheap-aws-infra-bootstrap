terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
    }
  }
}

resource "aws_ssm_parameter" "plain" {
  for_each = var.parameters
  name     = "${var.prefix}/${each.key}"
  type     = "String"
  value    = each.value
  tags     = var.tags
}

