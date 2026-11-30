output "certificate_arn" {
  description = "Validated cert ARN; null until attach_custom_domain is true."
  value       = length(aws_acm_certificate_validation.this) > 0 ? aws_acm_certificate_validation.this[0].certificate_arn : null
}

output "validation_records" {
  description = "DNS records to create at your DNS provider to validate the certificate."
  value = length(aws_acm_certificate.this) > 0 ? [
    for o in aws_acm_certificate.this[0].domain_validation_options : {
      name  = o.resource_record_name
      type  = o.resource_record_type
      value = o.resource_record_value
    }
  ] : []
}
