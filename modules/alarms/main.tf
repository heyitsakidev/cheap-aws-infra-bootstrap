terraform {
  required_providers {
    aws = {
      source                = "hashicorp/aws"
      configuration_aliases = [aws.us_east_1]
    }
  }
}

locals {
  single_topic = var.aws_region == "us-east-1"
  # CloudFront metrics live in us-east-1, and alarms can only notify an SNS topic in
  # their own region, so CloudFront alarms use the us-east-1 topic.
  cloudfront_topic_arn = local.single_topic ? aws_sns_topic.main.arn : aws_sns_topic.us_east_1[0].arn
  api_dimensions       = { ApiId = var.api_id }
}

resource "aws_sns_topic" "main" {
  name = "${var.name_prefix}-alerts"
  tags = var.tags
}

resource "aws_sns_topic" "us_east_1" {
  provider = aws.us_east_1
  count    = local.single_topic ? 0 : 1
  name     = "${var.name_prefix}-alerts-use1"
  tags     = var.tags
}

# Each recipient must confirm the subscription email once per topic.
resource "aws_sns_topic_subscription" "main" {
  for_each  = toset(var.alert_emails)
  topic_arn = aws_sns_topic.main.arn
  protocol  = "email"
  endpoint  = each.value
}

resource "aws_sns_topic_subscription" "us_east_1" {
  provider  = aws.us_east_1
  for_each  = local.single_topic ? toset([]) : toset(var.alert_emails)
  topic_arn = aws_sns_topic.us_east_1[0].arn
  protocol  = "email"
  endpoint  = each.value
}

# ---- API Gateway: "is Lambda still the right fit?" signals ----

resource "aws_cloudwatch_metric_alarm" "api_integration_latency" {
  alarm_name          = "${var.name_prefix}-api-integration-latency-p95"
  alarm_description   = "Backend (Lambda) p95 latency is high for 15 min. Long-running work may not belong on Lambda."
  namespace           = "AWS/ApiGateway"
  metric_name         = "IntegrationLatency"
  dimensions          = local.api_dimensions
  extended_statistic  = "p95"
  period              = 300
  evaluation_periods  = 3
  threshold           = var.integration_latency_p95_ms
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.main.arn]
  tags                = var.tags
}

resource "aws_cloudwatch_metric_alarm" "api_latency" {
  alarm_name          = "${var.name_prefix}-api-latency-p99"
  alarm_description   = "p99 latency is near the 30s HTTP API hard timeout."
  namespace           = "AWS/ApiGateway"
  metric_name         = "Latency"
  dimensions          = local.api_dimensions
  extended_statistic  = "p99"
  period              = 300
  evaluation_periods  = 3
  threshold           = var.latency_p99_ms
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.main.arn]
  tags                = var.tags
}

resource "aws_cloudwatch_metric_alarm" "api_5xx" {
  alarm_name          = "${var.name_prefix}-api-5xx"
  alarm_description   = "Backend 5xx responses (crashes, timeouts, 504s)."
  namespace           = "AWS/ApiGateway"
  metric_name         = "5xx"
  dimensions          = local.api_dimensions
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = var.api_5xx_threshold
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.main.arn]
  tags                = var.tags
}

resource "aws_cloudwatch_metric_alarm" "api_sustained_requests" {
  alarm_name          = "${var.name_prefix}-api-sustained-traffic"
  alarm_description   = "Request volume stayed above the threshold for 24 straight hours: always-on load, where containers can be cheaper than Lambda."
  namespace           = "AWS/ApiGateway"
  metric_name         = "Count"
  dimensions          = local.api_dimensions
  statistic           = "Sum"
  period              = 3600
  evaluation_periods  = 24
  datapoints_to_alarm = 24
  threshold           = var.sustained_requests_per_hour
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.main.arn]
  tags                = var.tags
}

# ---- Lambda: account-wide metrics (no per-function alarms) ----

resource "aws_cloudwatch_metric_alarm" "lambda_concurrency" {
  count               = var.enable_account_level_alarms ? 1 : 0
  alarm_name          = "${var.name_prefix}-lambda-concurrency-high"
  alarm_description   = "Account Lambda concurrency stayed near its limit for an hour: constant load or a throttling risk."
  namespace           = "AWS/Lambda"
  metric_name         = "ConcurrentExecutions"
  statistic           = "Maximum"
  period              = 300
  evaluation_periods  = 12
  threshold           = var.lambda_concurrency_limit * var.lambda_concurrency_threshold_pct / 100
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.main.arn]
  tags                = var.tags
}

resource "aws_cloudwatch_metric_alarm" "lambda_throttles" {
  count               = var.enable_account_level_alarms ? 1 : 0
  alarm_name          = "${var.name_prefix}-lambda-throttles"
  alarm_description   = "Lambda invocations are being throttled (concurrency ceiling reached)."
  namespace           = "AWS/Lambda"
  metric_name         = "Throttles"
  statistic           = "Sum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [aws_sns_topic.main.arn]
  tags                = var.tags
}

# ---- CloudFront (us-east-1) ----

resource "aws_cloudwatch_metric_alarm" "cf_5xx" {
  provider            = aws.us_east_1
  alarm_name          = "${var.name_prefix}-cloudfront-5xx-rate"
  alarm_description   = "CloudFront 5xx error rate is high."
  namespace           = "AWS/CloudFront"
  metric_name         = "5xxErrorRate"
  dimensions          = { DistributionId = var.distribution_id, Region = "Global" }
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 3
  threshold           = var.cloudfront_5xx_rate_pct
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [local.cloudfront_topic_arn]
  tags                = var.tags
}

resource "aws_cloudwatch_metric_alarm" "cf_4xx" {
  provider            = aws.us_east_1
  alarm_name          = "${var.name_prefix}-cloudfront-4xx-rate"
  alarm_description   = "CloudFront 4xx error rate is high (broken links, auth problems, bad deploy)."
  namespace           = "AWS/CloudFront"
  metric_name         = "4xxErrorRate"
  dimensions          = { DistributionId = var.distribution_id, Region = "Global" }
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 3
  threshold           = var.cloudfront_4xx_rate_pct
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [local.cloudfront_topic_arn]
  tags                = var.tags
}

resource "aws_cloudwatch_metric_alarm" "cf_origin_latency" {
  provider            = aws.us_east_1
  count               = var.enable_additional_metrics ? 1 : 0
  alarm_name          = "${var.name_prefix}-cloudfront-origin-latency-p95"
  alarm_description   = "Origin latency seen by CloudFront is high. Needs CloudFront additional metrics (paid)."
  namespace           = "AWS/CloudFront"
  metric_name         = "OriginLatency"
  dimensions          = { DistributionId = var.distribution_id, Region = "Global" }
  extended_statistic  = "p95"
  period              = 300
  evaluation_periods  = 3
  threshold           = var.origin_latency_p95_ms
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "notBreaching"
  alarm_actions       = [local.cloudfront_topic_arn]
  tags                = var.tags
}
