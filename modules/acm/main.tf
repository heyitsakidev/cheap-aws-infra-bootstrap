terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
    }
  }
}

# Must run on the us-east-1 provider (CloudFront requirement); the root passes it in.
resource "aws_acm_certificate" "this" {
  count             = var.domain_name != "" ? 1 : 0
  domain_name       = var.domain_name
  validation_method = "DNS"
  tags              = var.tags

  lifecycle {
    create_before_destroy = true
  }
}

# Only in phase 2. DNS lives outside AWS, so no record fqdns are passed: this just
# waits (up to 5m) for ACM to report Issued, and fails loudly if it is still pending.
resource "aws_acm_certificate_validation" "this" {
  count           = var.domain_name != "" && var.attach_custom_domain ? 1 : 0
  certificate_arn = aws_acm_certificate.this[0].arn

  timeouts {
    create = "5m"
  }
}
