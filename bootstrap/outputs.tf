output "state_bucket_name" {
  description = "Put this in <env>.backend.hcl as `bucket`."
  value       = aws_s3_bucket.state.bucket
}

output "state_bucket_region" {
  description = "Put this in <env>.backend.hcl as `region`."
  value       = var.aws_region
}
