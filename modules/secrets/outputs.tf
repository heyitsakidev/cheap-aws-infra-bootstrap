output "secret_ids" {
  description = "Secret names, in the order of secret_names. Pass to scripts/upsert-secrets.* --secret-id."
  value       = [for n in var.secret_names : "${var.prefix}/${n}"]
}
