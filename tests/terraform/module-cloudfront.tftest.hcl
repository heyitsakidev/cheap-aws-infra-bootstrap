mock_provider "aws" {}

variables {
  name_prefix                 = "acme-prod"
  bucket_id                   = "acme-bucket"
  bucket_arn                  = "arn:aws:s3:::acme-bucket"
  bucket_regional_domain_name = "acme-bucket.s3.us-east-1.amazonaws.com"
  api_domain                  = "abc123.execute-api.us-east-1.amazonaws.com"
  strip_api_prefix            = true
}

run "api_behavior_all_methods_no_cache" {
  command = plan
  module {
    source = "./modules/cloudfront"
  }
  assert {
    condition     = aws_cloudfront_distribution.this.ordered_cache_behavior[0].path_pattern == "/api/*" && length(aws_cloudfront_distribution.this.ordered_cache_behavior[0].allowed_methods) == 7
    error_message = "/api/* with all 7 methods expected"
  }
  assert {
    condition     = data.aws_cloudfront_cache_policy.disabled.name == "Managed-CachingDisabled" && data.aws_cloudfront_origin_request_policy.all_viewer_except_host.name == "Managed-AllViewerExceptHostHeader"
    error_message = "managed policies expected"
  }
}

run "no_custom_error_responses_ever" {
  command = plan
  module {
    source = "./modules/cloudfront"
  }
  assert {
    condition     = length(aws_cloudfront_distribution.this.custom_error_response) == 0
    error_message = "error responses are distribution-wide and would disguise API 403/404 as the SPA; routing is done by a function instead"
  }
}

run "spa_function_on_default_behavior_when_enabled" {
  command = plan
  module {
    source = "./modules/cloudfront"
  }
  assert {
    condition     = length(aws_cloudfront_function.spa_rewrite) == 1 && length(aws_cloudfront_distribution.this.default_cache_behavior[0].function_association) == 1
    error_message = "spa rewrite function must exist and be attached to the default behavior"
  }
  assert {
    condition     = one(aws_cloudfront_distribution.this.default_cache_behavior[0].function_association).event_type == "viewer-request"
    error_message = "must be a viewer-request function"
  }
}

run "spa_function_absent_when_disabled" {
  command = plan
  module {
    source = "./modules/cloudfront"
  }
  variables {
    spa_fallback = false
  }
  assert {
    condition     = length(aws_cloudfront_function.spa_rewrite) == 0 && length(aws_cloudfront_distribution.this.default_cache_behavior[0].function_association) == 0
    error_message = "no spa function expected"
  }
}

run "strip_function_only_on_api_behaviors_when_true" {
  command = plan
  module {
    source = "./modules/cloudfront"
  }
  variables {
    spa_fallback = false
  }
  assert {
    condition     = length(aws_cloudfront_function.strip_api) == 1 && length(aws_cloudfront_distribution.this.default_cache_behavior[0].function_association) == 0
    error_message = "strip function must not be on the default behavior"
  }
  assert {
    condition     = alltrue([for b in aws_cloudfront_distribution.this.ordered_cache_behavior : length(b.function_association) == 1])
    error_message = "strip function must be on every /api behavior"
  }
}

run "no_strip_function_when_false" {
  command = plan
  module {
    source = "./modules/cloudfront"
  }
  variables {
    strip_api_prefix = false
  }
  assert {
    condition     = length(aws_cloudfront_function.strip_api) == 0 && alltrue([for b in aws_cloudfront_distribution.this.ordered_cache_behavior : length(b.function_association) == 0])
    error_message = "no strip function expected"
  }
}

run "bare_api_path_also_routes_to_api" {
  command = plan
  module {
    source = "./modules/cloudfront"
  }
  assert {
    condition     = [for b in aws_cloudfront_distribution.this.ordered_cache_behavior : b.path_pattern] == ["/api/*", "/api"]
    error_message = "both /api/* and /api must route to the API origin"
  }
}

run "default_cert_in_phase_1" {
  command = plan
  module {
    source = "./modules/cloudfront"
  }
  assert {
    condition     = aws_cloudfront_distribution.this.viewer_certificate[0].cloudfront_default_certificate == true && length(aws_cloudfront_distribution.this.aliases) == 0
    error_message = "default cert and no aliases expected"
  }
}

run "custom_domain_when_attached" {
  command = plan
  module {
    source = "./modules/cloudfront"
  }
  variables {
    domain_name          = "app.example.com"
    certificate_arn      = "arn:aws:acm:us-east-1:123456789012:certificate/abc"
    attach_custom_domain = true
  }
  assert {
    condition     = contains(aws_cloudfront_distribution.this.aliases, "app.example.com") && aws_cloudfront_distribution.this.viewer_certificate[0].ssl_support_method == "sni-only" && aws_cloudfront_distribution.this.viewer_certificate[0].acm_certificate_arn == "arn:aws:acm:us-east-1:123456789012:certificate/abc"
    error_message = "alias + ACM cert expected"
  }
}

run "oac_s3_origin_signing_always" {
  command = plan
  module {
    source = "./modules/cloudfront"
  }
  assert {
    condition     = aws_cloudfront_origin_access_control.s3.signing_behavior == "always" && aws_cloudfront_origin_access_control.s3.origin_access_control_origin_type == "s3"
    error_message = "OAC signing always expected"
  }
}

run "additional_metrics_toggle" {
  command = plan
  module {
    source = "./modules/cloudfront"
  }
  assert {
    condition     = length(aws_cloudfront_monitoring_subscription.this) == 0
    error_message = "off by default"
  }
}

run "additional_metrics_on" {
  command = plan
  module {
    source = "./modules/cloudfront"
  }
  variables {
    enable_additional_metrics = true
  }
  assert {
    condition     = length(aws_cloudfront_monitoring_subscription.this) == 1
    error_message = "monitoring subscription expected"
  }
}
