variable "prefix" {
  description = "/<project>/<env>"
  type        = string
}

variable "parameters" {
  description = "Non-secret config, name => value, managed by Terraform. Values are stored in Terraform state: never put secrets here."
  type        = map(string)
  default     = {}
}


variable "tags" {
  type    = map(string)
  default = {}
}
