
variable "project_name" {
  description = "Name of the project"
  type        = string
}

variable "environment" {
  description = "Deployment environment"
  type        = string
}

variable "resource_suffix" {
  description = "Suffix for resource names"
  type        = string
}

variable "main_queue_arn" {
  description = "ARN of the main SQS queue"
  type        = string
}

variable "dlq_arn" {
  description = "ARN of the dead letter queue"
  type        = string
}

variable "invoice_records_table_arn" {
  description = "ARN of the invoice records DynamoDB table"
  type        = string
}

variable "invoice_failures_table_arn" {
  description = "ARN of the invoice failures DynamoDB table"
  type        = string
}
