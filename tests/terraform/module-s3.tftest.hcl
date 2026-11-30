mock_provider "aws" {}

variables {
  name_prefix = "acme-prod"
}

run "bucket_name_uses_prefix" {
  command = plan
  module {
    source = "./modules/s3"
  }
  assert {
    condition     = startswith(aws_s3_bucket.frontend.bucket_prefix, "acme-prod")
    error_message = "bucket prefix must start with name_prefix"
  }
}

run "public_access_fully_blocked" {
  command = plan
  module {
    source = "./modules/s3"
  }
  assert {
    condition = alltrue([
      aws_s3_bucket_public_access_block.frontend.block_public_acls,
      aws_s3_bucket_public_access_block.frontend.block_public_policy,
      aws_s3_bucket_public_access_block.frontend.ignore_public_acls,
      aws_s3_bucket_public_access_block.frontend.restrict_public_buckets,
    ])
    error_message = "public access must be blocked"
  }
}

run "versioning_enabled" {
  command = plan
  module {
    source = "./modules/s3"
  }
  assert {
    condition     = aws_s3_bucket_versioning.frontend.versioning_configuration[0].status == "Enabled"
    error_message = "versioning expected"
  }
}

run "bucket_is_force_destroyable" {
  command = plan
  module {
    source = "./modules/s3"
  }
  assert {
    condition     = aws_s3_bucket.frontend.force_destroy == true
    error_message = "frontend bucket must be force_destroy so teardown works with uploaded, versioned objects"
  }
}
