output "sns_topic_arns" {
  description = "main = API/Lambda alarms; us_east_1 = CloudFront alarms (same topic when the main region is us-east-1)."
  value = {
    main      = aws_sns_topic.main.arn
    us_east_1 = local.cloudfront_topic_arn
  }
}
