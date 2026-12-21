
output "invoice_processor_function_name" {
  description = "Invoice processor Lambda function name"
  value       = aws_lambda_function.invoice_processor.function_name
}

output "invoice_processor_function_arn" {
  description = "Invoice processor Lambda function ARN"
  value       = aws_lambda_function.invoice_processor.arn
}

output "invoice_failure_handler_function_name" {
  description = "Failure handler Lambda function name"
  value       = aws_lambda_function.invoice_failure_handler.function_name
}

output "invoice_failure_handler_function_arn" {
  description = "Failure handler Lambda function ARN"
  value       = aws_lambda_function.invoice_failure_handler.arn
}

output "invoice_processor_log_group_name" {
  description = "Invoice processor CloudWatch log group"
  value       = aws_cloudwatch_log_group.invoice_processor.name
}

output "invoice_failure_handler_log_group_name" {
  description = "Failure handler CloudWatch log group"
  value       = aws_cloudwatch_log_group.invoice_failure_handler.name
}

output "invoice_processor_event_source_mapping_uuid" {
  description = "Invoice processor event source mapping UUID"
  value       = aws_lambda_event_source_mapping.invoice_processor.uuid
}

output "invoice_failure_handler_event_source_mapping_uuid" {
  description = "Failure handler event source mapping UUID"
  value       = aws_lambda_event_source_mapping.invoice_failure_handler.uuid
}
