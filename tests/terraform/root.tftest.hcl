mock_provider "aws" {}

mock_provider "aws" {
  alias = "us_east_1"
}

variables {
  project_name       = "acme"
  environment        = "prod"
  monthly_budget_usd = 50
  alert_emails       = ["a@example.com"]
}

run "plans_with_required_vars_only" {
  command = plan
  variables {
    strip_api_prefix = true
  }
  assert {
    condition     = output.secret_ids == ["acme/prod/app"]
    error_message = "secret ids should be <project>/<env>/app"
  }
}

run "uses_project_dash_environment_prefix" {
  command = plan
  variables {
    strip_api_prefix = false
  }
  assert {
    condition     = module.budget.budget_name == "acme-prod-monthly"
    error_message = "resource names should start with acme-prod"
  }
}

run "rejects_attach_without_domain" {
  command = plan
  variables {
    strip_api_prefix     = true
    attach_custom_domain = true
    domain_name          = ""
  }
  expect_failures = [var.attach_custom_domain]
}

run "plans_in_us_east_1_with_single_topic" {
  command = plan
  variables {
    strip_api_prefix = true
    aws_region       = "us-east-1"
  }
}

run "plans_with_custom_domain_attached" {
  command = plan
  variables {
    strip_api_prefix     = true
    domain_name          = "app.example.com"
    attach_custom_domain = true
  }
}

run "rejects_uppercase_project_name" {
  command = plan
  variables {
    strip_api_prefix = true
    project_name     = "Acme"
  }
  expect_failures = [var.project_name]
}

run "rejects_project_name_with_underscore" {
  command = plan
  variables {
    strip_api_prefix = true
    project_name     = "my_project"
  }
  expect_failures = [var.project_name]
}

run "rejects_uppercase_environment" {
  command = plan
  variables {
    strip_api_prefix = true
    environment      = "Prod"
  }
  expect_failures = [var.environment]
}

run "rejects_names_too_long_for_s3_bucket_prefix" {
  command = plan
  variables {
    strip_api_prefix = true
    project_name     = "a-very-long-project-name"
    environment      = "production"
  }
  expect_failures = [var.environment]
}

run "accepts_names_at_the_length_limit" {
  command = plan
  variables {
    strip_api_prefix = true
    project_name     = "abcdefghijklmnopqrstuv"
    environment      = "prod"
  }
}

run "rejects_empty_alert_emails" {
  command = plan
  variables {
    strip_api_prefix = true
    alert_emails     = []
  }
  expect_failures = [var.alert_emails]
}

run "rejects_non_positive_budget" {
  command = plan
  variables {
    strip_api_prefix   = true
    monthly_budget_usd = 0
  }
  expect_failures = [var.monthly_budget_usd]
}
