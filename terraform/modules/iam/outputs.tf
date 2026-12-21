
output "invoice_processor_role_arn" {
  description = "ARN of the invoice processor execution role"
  value       = aws_iam_role.invoice_processor.arn

  depends_on = [
    aws_iam_role_policy.invoice_processor
  ]
}

output "invoice_processor_role_name" {
  description = "Name of the invoice processor execution role"
  value       = aws_iam_role.invoice_processor.name
}

output "invoice_failure_handler_role_arn" {
  description = "ARN of the failure handler execution role"
  value       = aws_iam_role.invoice_failure_handler.arn

  depends_on = [
    aws_iam_role_policy.invoice_failure_handler
  ]
}

output "invoice_failure_handler_role_name" {
  description = "Name of the failure handler execution role"
  value       = aws_iam_role.invoice_failure_handler.name
}

output "api_gateway_role_arn" {
  description = "ARN of the API Gateway execution role"
  value       = aws_iam_role.api_gateway.arn

  depends_on = [
    aws_iam_role_policy.api_gateway
  ]
}

output "api_gateway_role_name" {
  description = "Name of the API Gateway execution role"
  value       = aws_iam_role.api_gateway.name
}
