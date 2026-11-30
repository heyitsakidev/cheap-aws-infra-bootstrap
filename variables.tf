# ---- Required (no defaults on purpose) ----

variable "project_name" {
  description = "Short project name, used in resource names and secret/parameter paths. Lowercase letters, digits and hyphens (S3 bucket names require it)."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?$", var.project_name))
    error_message = "project_name must be lowercase letters, digits and hyphens, starting and ending with a letter or digit (for example \"acme\")."
  }
}

variable "environment" {
  description = "Environment name, e.g. dev, staging, uat, test, prod. Lowercase letters, digits and hyphens."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?$", var.environment))
    error_message = "environment must be lowercase letters, digits and hyphens, starting and ending with a letter or digit (for example \"prod\")."
  }

  # The frontend bucket is named "<project>-<environment>-frontend-<suffix>" using
  # bucket_prefix, which allows at most 37 characters before the suffix.
  validation {
    condition     = length(var.project_name) + length(var.environment) + 1 <= 27
    error_message = "project_name + \"-\" + environment must be at most 27 characters (the S3 bucket_prefix limit is 37 including \"-frontend-\")."
  }
}

variable "strip_api_prefix" {
  description = "true: CloudFront removes /api before the API (routes are written /users). false: the API receives /api/... (routes are written /api/users)."
  type        = bool
}

variable "monthly_budget_usd" {
  description = "Monthly cost budget in USD. Alerts at 50/80/100% actual and 100% forecast."
  type        = number

  validation {
    condition     = var.monthly_budget_usd > 0
    error_message = "monthly_budget_usd must be greater than 0."
  }
}

variable "alert_emails" {
  description = "Emails for budget and CloudWatch alerts."
  type        = list(string)

  validation {
    condition     = length(var.alert_emails) > 0
    error_message = "alert_emails must contain at least one address."
  }
}

# ---- General ----

variable "aws_region" {
  description = "Main region for S3, API Gateway and alarms."
  type        = string
  default     = "us-east-1"
}

variable "tags" {
  description = "Extra tags applied to everything."
  type        = map(string)
  default     = {}
}

# ---- Domain (two-phase, see README) ----

variable "domain_name" {
  description = "Custom domain, e.g. app.example.com. Empty = use the *.cloudfront.net URL only."
  type        = string
  default     = ""
}

variable "attach_custom_domain" {
  description = "Phase 2: set true once the ACM certificate shows Issued. Requires domain_name."
  type        = bool
  default     = false

  validation {
    condition     = !var.attach_custom_domain || var.domain_name != ""
    error_message = "attach_custom_domain = true requires domain_name to be set."
  }
}

# ---- Frontend / CloudFront ----

variable "spa_fallback" {
  description = "Serve /index.html for client-side routes (extension-less paths) via a CloudFront Function. API responses are never rewritten."
  type        = bool
  default     = true
}

variable "price_class" {
  description = "CloudFront price class."
  type        = string
  default     = "PriceClass_100"
}

variable "enable_cloudfront_additional_metrics" {
  description = "Paid CloudFront additional metrics (about $1/month); enables the origin latency alarm."
  type        = bool
  default     = false
}

# ---- API ----

variable "api_throttling_rate_limit" {
  description = "API Gateway steady-state requests/second (cost guard)."
  type        = number
  default     = 50
}

variable "api_throttling_burst_limit" {
  description = "API Gateway burst limit (cost guard)."
  type        = number
  default     = 100
}

# ---- Secrets and parameters ----

variable "secret_names" {
  description = "Secrets Manager secrets to create as placeholders (values set with scripts/upsert-secrets)."
  type        = list(string)
  default     = ["app"]
}

variable "parameters" {
  description = "Non-secret Parameter Store values, name => value. Stored in Terraform state: never put secrets here."
  type        = map(string)
  default     = {}
}


# ---- Budget and alarms ----

variable "budget_tag_filters" {
  description = "Optional tag => value map to scope the budget (shared accounts). Empty = whole account."
  type        = map(string)
  default     = {}
}

variable "enable_account_level_alarms" {
  description = "Lambda account-wide alarms. In a shared account enable in ONE environment only."
  type        = bool
  default     = true
}

variable "lambda_concurrency_limit" {
  type    = number
  default = 1000
}

variable "lambda_concurrency_threshold_pct" {
  type    = number
  default = 80
}

variable "integration_latency_p95_ms" {
  type    = number
  default = 10000
}

variable "latency_p99_ms" {
  type    = number
  default = 25000
}

variable "api_5xx_threshold" {
  type    = number
  default = 5
}

variable "sustained_requests_per_hour" {
  type    = number
  default = 36000
}

variable "cloudfront_5xx_rate_pct" {
  type    = number
  default = 5
}

variable "cloudfront_4xx_rate_pct" {
  type    = number
  default = 30
}

variable "origin_latency_p95_ms" {
  type    = number
  default = 5000
}
