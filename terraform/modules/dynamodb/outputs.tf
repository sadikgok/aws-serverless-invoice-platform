
output "invoice_records_table_name" {
  description = "Name of the invoice records table"
  value       = aws_dynamodb_table.invoice_records.name
}

output "invoice_records_table_arn" {
  description = "ARN of the invoice records table"
  value       = aws_dynamodb_table.invoice_records.arn
}

output "invoice_failures_table_name" {
  description = "Name of the invoice failures table"
  value       = aws_dynamodb_table.invoice_failures.name
}

output "invoice_failures_table_arn" {
  description = "ARN of the invoice failures table"
  value       = aws_dynamodb_table.invoice_failures.arn
}
