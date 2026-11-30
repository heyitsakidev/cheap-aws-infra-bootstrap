mock_provider "aws" {}

variables {
  prefix = "/acme/prod"
}

run "plain_parameters_are_String" {
  command = plan
  module {
    source = "./modules/ssm"
  }
  variables {
    parameters = { "api/url" = "https://x" }
  }
  assert {
    condition     = aws_ssm_parameter.plain["api/url"].type == "String" && aws_ssm_parameter.plain["api/url"].name == "/acme/prod/api/url"
    error_message = "String param with prefixed name expected"
  }
}

run "empty_inputs_create_nothing" {
  command = plan
  module {
    source = "./modules/ssm"
  }
  assert {
    condition     = length(aws_ssm_parameter.plain) == 0
    error_message = "nothing expected"
  }
}
