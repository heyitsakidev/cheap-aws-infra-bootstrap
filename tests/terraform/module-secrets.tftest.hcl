mock_provider "aws" {}

variables {
  prefix = "acme/prod"
}

run "one_secret_per_name" {
  command = plan
  module {
    source = "./modules/secrets"
  }
  variables {
    secret_names = ["app", "db"]
  }
  assert {
    condition     = length(aws_secretsmanager_secret.this) == 2
    error_message = "one secret per name expected"
  }
}

run "names_use_prefix" {
  command = plan
  module {
    source = "./modules/secrets"
  }
  assert {
    condition     = aws_secretsmanager_secret.this["app"].name == "acme/prod/app"
    error_message = "name must be <prefix>/<name>"
  }
}

run "output_lists_names" {
  command = plan
  module {
    source = "./modules/secrets"
  }
  assert {
    condition     = output.secret_ids == ["acme/prod/app"]
    error_message = "secret_ids should list the secret names"
  }
}
