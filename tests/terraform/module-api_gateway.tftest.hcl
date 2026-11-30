mock_provider "aws" {}

variables {
  name_prefix = "acme-prod"
}

run "http_protocol" {
  command = plan
  module {
    source = "./modules/api_gateway"
  }
  assert {
    condition     = aws_apigatewayv2_api.this.protocol_type == "HTTP"
    error_message = "HTTP API expected"
  }
}

run "default_stage_auto_deploy" {
  command = plan
  module {
    source = "./modules/api_gateway"
  }
  assert {
    condition     = aws_apigatewayv2_stage.default.auto_deploy == true
    error_message = "auto deploy expected"
  }
}

run "stage_name_is_default" {
  command = plan
  module {
    source = "./modules/api_gateway"
  }
  assert {
    condition     = aws_apigatewayv2_stage.default.name == "$default"
    error_message = "stage must be $default"
  }
}

run "throttle_defaults_applied" {
  command = plan
  module {
    source = "./modules/api_gateway"
  }
  assert {
    condition     = aws_apigatewayv2_stage.default.default_route_settings[0].throttling_rate_limit == 50 && aws_apigatewayv2_stage.default.default_route_settings[0].throttling_burst_limit == 100
    error_message = "throttle defaults 50/100 expected"
  }
}
