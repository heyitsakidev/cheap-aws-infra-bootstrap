variable "name" {
  type = string
}

variable "monthly_budget_usd" {
  description = "Monthly cost budget in USD."
  type        = number

  validation {
    condition     = var.monthly_budget_usd > 0
    error_message = "monthly_budget_usd must be greater than 0."
  }
}

variable "alert_emails" {
  description = "Addresses notified at 50/80/100% actual and 100% forecast."
  type        = list(string)

  validation {
    condition     = length(var.alert_emails) > 0
    error_message = "alert_emails must contain at least one address."
  }
}

variable "tag_filters" {
  description = "Optional tag => value map. Empty means the whole account. Tags must be activated as cost allocation tags."
  type        = map(string)
  default     = {}
}
