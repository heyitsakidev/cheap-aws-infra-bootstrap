mock_provider "aws" {}

run "no_domain_creates_nothing" {
  command = plan
  module {
    source = "./modules/acm"
  }
  variables {
    domain_name          = ""
    attach_custom_domain = false
  }
  assert {
    condition     = length(aws_acm_certificate.this) == 0 && length(aws_acm_certificate_validation.this) == 0
    error_message = "nothing expected without a domain"
  }
}

run "domain_creates_cert_only_in_phase_1" {
  command = plan
  module {
    source = "./modules/acm"
  }
  variables {
    domain_name          = "app.example.com"
    attach_custom_domain = false
  }
  assert {
    condition     = length(aws_acm_certificate.this) == 1 && length(aws_acm_certificate_validation.this) == 0
    error_message = "cert without validation expected in phase 1"
  }
}

run "attach_creates_validation" {
  command = plan
  module {
    source = "./modules/acm"
  }
  variables {
    domain_name          = "app.example.com"
    attach_custom_domain = true
  }
  assert {
    condition     = length(aws_acm_certificate_validation.this) == 1
    error_message = "validation expected when attaching"
  }
}

run "cert_uses_dns_validation" {
  command = plan
  module {
    source = "./modules/acm"
  }
  variables {
    domain_name          = "app.example.com"
    attach_custom_domain = false
  }
  assert {
    condition     = aws_acm_certificate.this[0].validation_method == "DNS"
    error_message = "DNS validation expected"
  }
}
