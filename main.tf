locals {
  name_prefix = "${var.project_name}-${var.environment}"
  tags = merge(var.tags, {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "terraform"
  })
}

module "s3" {
  source      = "./modules/s3"
  name_prefix = local.name_prefix
  tags        = local.tags
}

module "acm" {
  source               = "./modules/acm"
  providers            = { aws = aws.us_east_1 }
  domain_name          = var.domain_name
  attach_custom_domain = var.attach_custom_domain
  tags                 = local.tags
}

module "api_gateway" {
  source                 = "./modules/api_gateway"
  name_prefix            = local.name_prefix
  throttling_rate_limit  = var.api_throttling_rate_limit
  throttling_burst_limit = var.api_throttling_burst_limit
  tags                   = local.tags
}

module "cloudfront" {
  source                      = "./modules/cloudfront"
  name_prefix                 = local.name_prefix
  bucket_id                   = module.s3.bucket_id
  bucket_arn                  = module.s3.bucket_arn
  bucket_regional_domain_name = module.s3.bucket_regional_domain_name
  api_domain                  = module.api_gateway.api_domain
  strip_api_prefix            = var.strip_api_prefix
  spa_fallback                = var.spa_fallback
  price_class                 = var.price_class
  domain_name                 = var.domain_name
  certificate_arn             = module.acm.certificate_arn
  attach_custom_domain        = var.attach_custom_domain
  enable_additional_metrics   = var.enable_cloudfront_additional_metrics
  tags                        = local.tags
}

module "secrets" {
  source       = "./modules/secrets"
  prefix       = "${var.project_name}/${var.environment}"
  secret_names = var.secret_names
  tags         = local.tags
}

module "ssm" {
  source     = "./modules/ssm"
  prefix     = "/${var.project_name}/${var.environment}"
  parameters = var.parameters
  tags       = local.tags
}

module "budget" {
  source             = "./modules/budget"
  name               = local.name_prefix
  monthly_budget_usd = var.monthly_budget_usd
  alert_emails       = var.alert_emails
  tag_filters        = var.budget_tag_filters
}

module "alarms" {
  source = "./modules/alarms"
  providers = {
    aws           = aws
    aws.us_east_1 = aws.us_east_1
  }
  name_prefix                      = local.name_prefix
  alert_emails                     = var.alert_emails
  api_id                           = module.api_gateway.api_id
  distribution_id                  = module.cloudfront.distribution_id
  aws_region                       = var.aws_region
  enable_account_level_alarms      = var.enable_account_level_alarms
  lambda_concurrency_limit         = var.lambda_concurrency_limit
  lambda_concurrency_threshold_pct = var.lambda_concurrency_threshold_pct
  integration_latency_p95_ms       = var.integration_latency_p95_ms
  latency_p99_ms                   = var.latency_p99_ms
  api_5xx_threshold                = var.api_5xx_threshold
  sustained_requests_per_hour      = var.sustained_requests_per_hour
  cloudfront_5xx_rate_pct          = var.cloudfront_5xx_rate_pct
  cloudfront_4xx_rate_pct          = var.cloudfront_4xx_rate_pct
  origin_latency_p95_ms            = var.origin_latency_p95_ms
  enable_additional_metrics        = var.enable_cloudfront_additional_metrics
  tags                             = local.tags
}
