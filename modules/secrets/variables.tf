variable "prefix" {
  description = "<project>/<env>"
  type        = string
}

variable "secret_names" {
  description = "Secrets to create. Each holds one JSON object of all keys for that environment."
  type        = list(string)
  default     = ["app"]
}

variable "tags" {
  type    = map(string)
  default = {}
}
