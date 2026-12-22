
output "sns_topic_name" {
  description = "SNS alerts topic name"
  value       = aws_sns_topic.alerts.name
}

output "sns_topic_arn" {
  description = "SNS alerts topic ARN"
  value       = aws_sns_topic.alerts.arn
}

output "dashboard_name" {
  description = "CloudWatch operations dashboard name"
  value       = aws_cloudwatch_dashboard.operations.dashboard_name
}

output "custom_metric_namespace" {
  description = "Application custom metric namespace"
  value       = local.metric_namespace
}

output "custom_metric_name" {
  description = "Invoice failure custom metric name"
  value       = local.metric_name
}

output "alarm_names" {
  description = "CloudWatch alarm names"

  value = [
    aws_cloudwatch_metric_alarm.invoice_failures.alarm_name,
    aws_cloudwatch_metric_alarm.queue_age.alarm_name,
    aws_cloudwatch_metric_alarm.lambda_errors.alarm_name,
    aws_cloudwatch_metric_alarm.lambda_throttles.alarm_name,
    aws_cloudwatch_metric_alarm.dlq_messages.alarm_name,
    aws_cloudwatch_metric_alarm.archived_failures.alarm_name
  ]
}
