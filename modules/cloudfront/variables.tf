variable "name_prefix" {
  type = string
}

variable "bucket_id" {
  type = string
}

variable "bucket_arn" {
  type = string
}

variable "bucket_regional_domain_name" {
  type = string
}

variable "api_domain" {
  description = "API Gateway host (no scheme), used as the /api/* origin."
  type        = string
}

variable "strip_api_prefix" {
  description = "true: a CloudFront Function removes the /api prefix before the API (routes are /users). false: routes must include /api. No default on purpose."
  type        = bool
}

variable "spa_fallback" {
  description = "Serve /index.html for client-side routes (extension-less paths) via a viewer-request CloudFront Function on the SPA behavior. API behaviors are never affected."
  type        = bool
  default     = true
}

variable "price_class" {
  type    = string
  default = "PriceClass_100"
}

variable "domain_name" {
  type    = string
  default = ""
}

variable "certificate_arn" {
  description = "Validated ACM cert (us-east-1). Only used when attach_custom_domain is true."
  type        = string
  default     = null
}

variable "attach_custom_domain" {
  type    = bool
  default = false
}

variable "enable_additional_metrics" {
  description = "Paid CloudFront additional metrics (needed for origin latency alarm)."
  type        = bool
  default     = false
}

variable "tags" {
  type    = map(string)
  default = {}
}
