output "main_queue_name" {
  description = "Main queue name"
  value       = aws_sqs_queue.main.name
}

output "main_queue_url" {
  description = "Main queue URL"
  value       = aws_sqs_queue.main.id
}

output "main_queue_arn" {
  description = "Main queue ARN"
  value       = aws_sqs_queue.main.arn
}

output "dlq_name" {
  description = "Dead letter queue name"
  value       = aws_sqs_queue.dlq.name
}

output "dlq_url" {
  description = "Dead letter queue URL"
  value       = aws_sqs_queue.dlq.id
}

output "dlq_arn" {
  description = "Dead letter queue ARN"
  value       = aws_sqs_queue.dlq.arn
}