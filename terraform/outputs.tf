output "aws_account_id" {
  description = "AWS account ID"
  value       = data.aws_caller_identity.current.account_id
}

output "aws_region" {
  description = "AWS deployment region"
  value       = var.aws_region
}

output "project_name" {
  description = "Project name"
  value       = var.project_name
}

output "environment" {
  description = "Deployment environment"
  value       = var.environment
}

output "main_queue_name" {
  description = "Invoice processing queue name"
  value       = module.sqs.main_queue_name
}

output "main_queue_url" {
  description = "Invoice processing queue URL"
  value       = module.sqs.main_queue_url
}

output "main_queue_arn" {
  description = "Invoice processing queue ARN"
  value       = module.sqs.main_queue_arn
}

output "dlq_name" {
  description = "Dead letter queue name"
  value       = module.sqs.dlq_name
}

output "dlq_url" {
  description = "Dead letter queue URL"
  value       = module.sqs.dlq_url
}

output "dlq_arn" {
  description = "Dead letter queue ARN"
  value       = module.sqs.dlq_arn
}


output "invoice_records_table_name" {
  description = "Invoice records DynamoDB table name"
  value       = module.dynamodb.invoice_records_table_name
}

output "invoice_records_table_arn" {
  description = "Invoice records DynamoDB table ARN"
  value       = module.dynamodb.invoice_records_table_arn
}

output "invoice_failures_table_name" {
  description = "Invoice failures DynamoDB table name"
  value       = module.dynamodb.invoice_failures_table_name
}

output "invoice_failures_table_arn" {
  description = "Invoice failures DynamoDB table ARN"
  value       = module.dynamodb.invoice_failures_table_arn
}


output "invoice_processor_role_arn" {
  description = "Invoice processor Lambda execution role ARN"
  value       = module.iam.invoice_processor_role_arn
}

output "invoice_failure_handler_role_arn" {
  description = "Failure handler Lambda execution role ARN"
  value       = module.iam.invoice_failure_handler_role_arn
}

output "api_gateway_role_arn" {
  description = "API Gateway execution role ARN"
  value       = module.iam.api_gateway_role_arn
}


output "invoice_processor_function_name" {
  description = "Invoice processor Lambda function name"
  value       = module.lambda.invoice_processor_function_name
}

output "invoice_processor_function_arn" {
  description = "Invoice processor Lambda function ARN"
  value       = module.lambda.invoice_processor_function_arn
}

output "invoice_failure_handler_function_name" {
  description = "Failure handler Lambda function name"
  value       = module.lambda.invoice_failure_handler_function_name
}

output "invoice_failure_handler_function_arn" {
  description = "Failure handler Lambda function ARN"
  value       = module.lambda.invoice_failure_handler_function_arn
}

output "invoice_processor_log_group_name" {
  description = "Invoice processor CloudWatch log group"
  value       = module.lambda.invoice_processor_log_group_name
}

output "invoice_failure_handler_log_group_name" {
  description = "Failure handler CloudWatch log group"
  value       = module.lambda.invoice_failure_handler_log_group_name
}

output "invoice_processor_event_source_mapping_uuid" {
  description = "Invoice processor event source mapping UUID"
  value       = module.lambda.invoice_processor_event_source_mapping_uuid
}

output "invoice_failure_handler_event_source_mapping_uuid" {
  description = "Failure handler event source mapping UUID"
  value       = module.lambda.invoice_failure_handler_event_source_mapping_uuid
}


output "api_id" {
  description = "Invoice HTTP API ID"
  value       = module.api_gateway.api_id
}

output "api_endpoint" {
  description = "Invoice HTTP API endpoint"
  value       = module.api_gateway.api_endpoint
}

output "api_execution_arn" {
  description = "Invoice HTTP API execution ARN"
  value       = module.api_gateway.api_execution_arn
}

output "invoice_submit_url" {
  description = "Invoice submission URL"
  value       = module.api_gateway.invoice_submit_url
}

output "api_stage_name" {
  description = "API Gateway stage name"
  value       = module.api_gateway.stage_name
}

output "api_gateway_log_group_name" {
  description = "API Gateway CloudWatch log group"
  value       = module.api_gateway.api_gateway_log_group_name
}


output "sns_topic_arn" {
  description = "SNS alerts topic ARN"
  value       = module.monitoring.sns_topic_arn
}

output "sns_topic_name" {
  description = "SNS alerts topic name"
  value       = module.monitoring.sns_topic_name
}

output "dashboard_name" {
  description = "CloudWatch operations dashboard name"
  value       = module.monitoring.dashboard_name
}

output "custom_metric_namespace" {
  description = "Application custom metric namespace"
  value       = module.monitoring.custom_metric_namespace
}

output "custom_metric_name" {
  description = "Invoice failure custom metric name"
  value       = module.monitoring.custom_metric_name
}

output "alarm_names" {
  description = "CloudWatch alarm names"
  value       = module.monitoring.alarm_names
}

