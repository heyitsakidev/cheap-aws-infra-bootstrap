terraform {
  required_providers {
    aws = {
      source = "hashicorp/aws"
    }
  }
}

# Empty HTTP API. Routes and Lambda integrations are attached by the user's own
# tooling (Serverless Framework, SAM, CDK). The stage is fully owned here.
resource "aws_apigatewayv2_api" "this" {
  name          = "${var.name_prefix}-api"
  protocol_type = "HTTP"
  tags          = var.tags
}

resource "aws_apigatewayv2_stage" "default" {
  api_id      = aws_apigatewayv2_api.this.id
  name        = "$default"
  auto_deploy = true
  tags        = var.tags

  default_route_settings {
    throttling_rate_limit  = var.throttling_rate_limit
    throttling_burst_limit = var.throttling_burst_limit
  }
}
