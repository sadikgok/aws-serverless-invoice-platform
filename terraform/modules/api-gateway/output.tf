
output "api_id" {
  description = "HTTP API ID"
  value       = aws_apigatewayv2_api.invoice_api.id
}

output "api_name" {
  description = "HTTP API name"
  value       = aws_apigatewayv2_api.invoice_api.name
}

output "api_endpoint" {
  description = "Base HTTP API endpoint"
  value       = aws_apigatewayv2_api.invoice_api.api_endpoint
}

output "api_execution_arn" {
  description = "HTTP API execution ARN"
  value       = aws_apigatewayv2_api.invoice_api.execution_arn
}

output "stage_name" {
  description = "API Gateway stage name"
  value       = aws_apigatewayv2_stage.default.name
}

output "invoice_submit_url" {
  description = "Invoice submission endpoint"

  value = "${trimsuffix(aws_apigatewayv2_stage.default.invoke_url, "/")}${split(" ", var.route_key)[1]}"
}

output "api_gateway_log_group_name" {
  description = "API Gateway access log group name"
  value       = aws_cloudwatch_log_group.api_gateway.name
}

output "integration_id" {
  description = "SQS integration ID"
  value       = aws_apigatewayv2_integration.sqs.id
}
