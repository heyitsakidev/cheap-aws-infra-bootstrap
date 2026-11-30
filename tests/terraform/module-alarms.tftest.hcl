mock_provider "aws" {}

mock_provider "aws" {
  alias = "us_east_1"
}

variables {
  name_prefix     = "acme-prod"
  alert_emails    = ["a@example.com", "b@example.com"]
  api_id          = "abc123"
  distribution_id = "EDFDVBD6EXAMPLE"
  aws_region      = "eu-west-1"
}

run "single_topic_in_us_east_1" {
  command = plan
  module {
    source = "./modules/alarms"
  }
  variables {
    aws_region = "us-east-1"
  }
  assert {
    condition     = length(aws_sns_topic.us_east_1) == 0
    error_message = "no second topic expected in us-east-1"
  }
  assert {
    condition     = length(aws_sns_topic_subscription.main) == 2 && length(aws_sns_topic_subscription.us_east_1) == 0
    error_message = "one subscription per email on a single topic"
  }
}

run "two_topics_elsewhere" {
  command = plan
  module {
    source = "./modules/alarms"
  }
  assert {
    condition     = length(aws_sns_topic.us_east_1) == 1
    error_message = "second topic expected"
  }
  assert {
    condition     = length(aws_sns_topic_subscription.main) == 2 && length(aws_sns_topic_subscription.us_east_1) == 2
    error_message = "one subscription per email per topic"
  }
}

run "api_alarms_exist" {
  command = plan
  module {
    source = "./modules/alarms"
  }
  assert {
    condition     = aws_cloudwatch_metric_alarm.api_integration_latency.extended_statistic == "p95" && aws_cloudwatch_metric_alarm.api_integration_latency.threshold == 10000 && aws_cloudwatch_metric_alarm.api_integration_latency.metric_name == "IntegrationLatency"
    error_message = "integration latency p95 alarm"
  }
  assert {
    condition     = aws_cloudwatch_metric_alarm.api_latency.extended_statistic == "p99" && aws_cloudwatch_metric_alarm.api_latency.threshold == 25000
    error_message = "latency p99 alarm"
  }
  assert {
    condition     = aws_cloudwatch_metric_alarm.api_5xx.metric_name == "5xx" && aws_cloudwatch_metric_alarm.api_5xx.statistic == "Sum"
    error_message = "5xx alarm"
  }
  assert {
    condition     = aws_cloudwatch_metric_alarm.api_sustained_requests.period == 3600 && aws_cloudwatch_metric_alarm.api_sustained_requests.evaluation_periods == 24 && aws_cloudwatch_metric_alarm.api_sustained_requests.datapoints_to_alarm == 24 && aws_cloudwatch_metric_alarm.api_sustained_requests.metric_name == "Count"
    error_message = "sustained request alarm must be 24 of 24 hourly datapoints"
  }
}

run "account_alarms_enabled_by_default" {
  command = plan
  module {
    source = "./modules/alarms"
  }
  assert {
    condition     = aws_cloudwatch_metric_alarm.lambda_concurrency[0].threshold == 800 && aws_cloudwatch_metric_alarm.lambda_concurrency[0].metric_name == "ConcurrentExecutions"
    error_message = "concurrency threshold must be limit*pct/100 = 800"
  }
  assert {
    condition     = aws_cloudwatch_metric_alarm.lambda_throttles[0].threshold == 0 && aws_cloudwatch_metric_alarm.lambda_throttles[0].metric_name == "Throttles"
    error_message = "throttles > 0 alarm"
  }
}

run "account_alarms_toggle_off" {
  command = plan
  module {
    source = "./modules/alarms"
  }
  variables {
    enable_account_level_alarms = false
  }
  assert {
    condition     = length(aws_cloudwatch_metric_alarm.lambda_concurrency) == 0 && length(aws_cloudwatch_metric_alarm.lambda_throttles) == 0
    error_message = "account alarms must be off"
  }
}

run "cloudfront_alarms_exist" {
  command = plan
  module {
    source = "./modules/alarms"
  }
  assert {
    condition     = aws_cloudwatch_metric_alarm.cf_5xx.metric_name == "5xxErrorRate" && aws_cloudwatch_metric_alarm.cf_4xx.metric_name == "4xxErrorRate" && aws_cloudwatch_metric_alarm.cf_5xx.dimensions["DistributionId"] == "EDFDVBD6EXAMPLE"
    error_message = "cloudfront error rate alarms"
  }
}

run "origin_latency_alarm_only_with_additional_metrics" {
  command = plan
  module {
    source = "./modules/alarms"
  }
  assert {
    condition     = length(aws_cloudwatch_metric_alarm.cf_origin_latency) == 0
    error_message = "off by default"
  }
}

run "origin_latency_alarm_with_additional_metrics" {
  command = plan
  module {
    source = "./modules/alarms"
  }
  variables {
    enable_additional_metrics = true
  }
  assert {
    condition     = length(aws_cloudwatch_metric_alarm.cf_origin_latency) == 1
    error_message = "origin latency alarm expected"
  }
}

run "no_per_function_alarms" {
  command = plan
  module {
    source = "./modules/alarms"
  }
  assert {
    condition = alltrue([
      for a in [
        aws_cloudwatch_metric_alarm.api_integration_latency,
        aws_cloudwatch_metric_alarm.api_latency,
        aws_cloudwatch_metric_alarm.api_5xx,
        aws_cloudwatch_metric_alarm.api_sustained_requests,
        aws_cloudwatch_metric_alarm.cf_5xx,
        aws_cloudwatch_metric_alarm.cf_4xx,
      ] : !contains(keys(a.dimensions), "FunctionName")
    ])
    error_message = "no FunctionName dimensions allowed"
  }
}
