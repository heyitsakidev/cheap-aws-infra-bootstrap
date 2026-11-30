variable "name_prefix" {
  type = string
}

variable "alert_emails" {
  type = list(string)
}

variable "api_id" {
  type = string
}

variable "distribution_id" {
  type = string
}

variable "aws_region" {
  description = "Main region. When it is us-east-1 a single SNS topic is used."
  type        = string
}

variable "enable_account_level_alarms" {
  description = "Lambda account-wide concurrency/throttle alarms. In a shared account enable in ONE environment only."
  type        = bool
  default     = true
}

variable "lambda_concurrency_limit" {
  description = "Your account's Lambda concurrent executions limit."
  type        = number
  default     = 1000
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
  description = "5xx responses per 5 minutes that trigger the alarm."
  type        = number
  default     = 5
}

variable "sustained_requests_per_hour" {
  description = "Hourly request count that, if exceeded 24 hours in a row, signals always-on traffic."
  type        = number
  default     = 36000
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

variable "enable_additional_metrics" {
  description = "Create the origin latency alarm (requires CloudFront additional metrics)."
  type        = bool
  default     = false
}

variable "tags" {
  type    = map(string)
  default = {}
}
