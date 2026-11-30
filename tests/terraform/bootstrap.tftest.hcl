mock_provider "aws" {
  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "123456789012"
    }
  }
}

variables {
  project_name = "acme"
}

run "derives_bucket_name_from_account" {
  command = plan
  module {
    source = "./bootstrap"
  }

  assert {
    condition     = aws_s3_bucket.state.bucket == "acme-tfstate-123456789012"
    error_message = "bucket name should be <project>-tfstate-<account_id>"
  }
}

run "explicit_bucket_name_wins" {
  command = plan
  module {
    source = "./bootstrap"
  }

  variables {
    state_bucket_name = "my-bucket"
  }

  assert {
    condition     = aws_s3_bucket.state.bucket == "my-bucket"
    error_message = "explicit name should win"
  }
}

run "versioning_enabled" {
  command = plan
  module {
    source = "./bootstrap"
  }

  assert {
    condition     = aws_s3_bucket_versioning.state.versioning_configuration[0].status == "Enabled"
    error_message = "versioning must be enabled"
  }
}

run "public_access_blocked" {
  command = plan
  module {
    source = "./bootstrap"
  }

  assert {
    condition = alltrue([
      aws_s3_bucket_public_access_block.state.block_public_acls,
      aws_s3_bucket_public_access_block.state.block_public_policy,
      aws_s3_bucket_public_access_block.state.ignore_public_acls,
      aws_s3_bucket_public_access_block.state.restrict_public_buckets,
    ])
    error_message = "all public access block flags must be true"
  }
}

run "encryption_configured" {
  command = plan
  module {
    source = "./bootstrap"
  }

  assert {
    condition     = one(one(aws_s3_bucket_server_side_encryption_configuration.state.rule).apply_server_side_encryption_by_default).sse_algorithm == "AES256"
    error_message = "SSE-S3 expected"
  }
}

run "rejects_uppercase_project_name" {
  command = plan
  module {
    source = "./bootstrap"
  }
  variables {
    project_name = "Acme"
  }
  expect_failures = [var.project_name]
}

run "rejects_project_name_too_long_for_bucket_name" {
  command = plan
  module {
    source = "./bootstrap"
  }
  variables {
    project_name = "this-project-name-is-much-too-long-for-the-bucket"
  }
  expect_failures = [var.project_name]
}
