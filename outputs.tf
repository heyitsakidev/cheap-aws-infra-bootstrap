output "cloudfront_domain_name" {
  description = "Your site and API are live here immediately (https://<this>)."
  value       = module.cloudfront.distribution_domain_name
}

output "distribution_id" {
  description = "For `aws cloudfront create-invalidation`."
  value       = module.cloudfront.distribution_id
}

output "frontend_bucket" {
  description = "Upload your built SPA here (aws s3 sync)."
  value       = module.s3.bucket_id
}

output "api_id" {
  description = "Attach your Lambda routes to this HTTP API (e.g. Serverless provider.httpApi.id)."
  value       = module.api_gateway.api_id
}

output "api_endpoint" {
  description = "Direct API Gateway URL (bypasses CloudFront; useful for debugging)."
  value       = module.api_gateway.api_endpoint
}

output "acm_validation_records" {
  description = "Phase 1: create these DNS records at your DNS provider, then wait for the cert to show Issued."
  value       = module.acm.validation_records
}

output "dns_cname_target" {
  description = "Phase 2: point your domain (CNAME, or ALIAS/ANAME at an apex) to this value."
  value       = module.cloudfront.distribution_domain_name
}

output "secret_ids" {
  description = "Secret names for scripts/upsert-secrets --secret-id."
  value       = module.secrets.secret_ids
}

output "parameter_names" {
  value = module.ssm.parameter_names
}

output "sns_topic_arns" {
  description = "Alert topics. Each email recipient must confirm the subscription once per topic."
  value       = module.alarms.sns_topic_arns
}
