variable "name_prefix" {
  type = string
}

variable "throttling_rate_limit" {
  description = "Steady-state requests/second cap (cost guard)."
  type        = number
  default     = 50
}

variable "throttling_burst_limit" {
  description = "Burst cap (cost guard)."
  type        = number
  default     = 100
}

variable "tags" {
  type    = map(string)
  default = {}
}
