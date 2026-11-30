variable "domain_name" {
  description = "Custom domain. Empty creates nothing."
  type        = string
  default     = ""
}

variable "attach_custom_domain" {
  description = "Phase 2: wait for the cert to be Issued and expose it for CloudFront."
  type        = bool
  default     = false
}

variable "tags" {
  type    = map(string)
  default = {}
}
