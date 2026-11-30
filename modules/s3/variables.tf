variable "name_prefix" {
  description = "Prefix for resource names, e.g. <project>-<env>."
  type        = string
}

variable "tags" {
  type    = map(string)
  default = {}
}
