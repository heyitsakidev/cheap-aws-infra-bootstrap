# Copy to <env>.tfvars (e.g. dev.tfvars) and run:
#   terraform apply -var-file=dev.tfvars

# ---- Required ----
project_name = "myproject"
environment  = "dev"

# true : CloudFront removes /api before API Gateway, so your routes are written "/users".
# false: API Gateway receives the full path, so your routes are written "/api/users".
# Pick whichever matches how your APIs are written.
strip_api_prefix = true

monthly_budget_usd = 50
alert_emails       = ["you@example.com"]

# ---- General ----
aws_region = "us-east-1"
# tags     = { Owner = "platform" }

# ---- Custom domain (two-phase, see README) ----
# Phase 1: set domain_name, apply, create the ACM validation DNS record shown in the outputs.
# Phase 2: once the certificate shows "Issued", set attach_custom_domain = true and apply again.
# domain_name          = "app.example.com"
# attach_custom_domain = false

# ---- Frontend / CloudFront ----
# spa_fallback                         = true
# price_class                          = "PriceClass_100"
# enable_cloudfront_additional_metrics = false

# ---- API cost guard ----
# api_throttling_rate_limit  = 50
# api_throttling_burst_limit = 100

# ---- Secrets and parameters ----
# Secrets Manager secrets are created EMPTY; fill them with scripts/upsert-secrets.*.
# Do not put secrets in `parameters`: those values are stored in Terraform state.
# secret_names           = ["app"]
# parameters             = { "api/base-url" = "https://example.com/api" }

# ---- Budget scope (shared accounts) ----
# budget_tag_filters = { Environment = "dev" }

# ---- Alarms ----
# In a shared AWS account, enable the Lambda account-level alarms in ONE environment only.
# enable_account_level_alarms      = true
# lambda_concurrency_limit         = 1000
# lambda_concurrency_threshold_pct = 80
# integration_latency_p95_ms       = 10000
# latency_p99_ms                   = 25000
# api_5xx_threshold                = 5
# sustained_requests_per_hour      = 36000
# cloudfront_5xx_rate_pct          = 5
# cloudfront_4xx_rate_pct          = 30
# origin_latency_p95_ms            = 5000
