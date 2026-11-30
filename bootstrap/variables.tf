variable "project_name" {
  description = "Project name, used to derive the state bucket name. Lowercase letters, digits and hyphens, at most 42 characters."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?$", var.project_name)) && length(var.project_name) <= 42
    error_message = "project_name must be lowercase letters, digits and hyphens (starting and ending with a letter or digit) and at most 42 characters, so \"<project>-tfstate-<12-digit account id>\" fits the 63-character S3 bucket name limit."
  }
}

variable "aws_region" {
  description = "Region for the state bucket."
  type        = string
  default     = "us-east-1"
}

variable "state_bucket_name" {
  description = "Explicit state bucket name. Empty derives <project_name>-tfstate-<account_id>."
  type        = string
  default     = ""
}
