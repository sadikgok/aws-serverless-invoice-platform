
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

variable "aws_region" {
  description = "AWS deployment region"
  type        = string
}

variable "notification_email" {
  description = "Email address for alarm notifications"
  type        = string
}

variable "main_queue_name" {
  description = "Main SQS queue name"
  type        = string
}

variable "dlq_name" {
  description = "Dead letter queue name"
  type        = string
}

variable "invoice_processor_function_name" {
  description = "Invoice processor Lambda function name"
  type        = string
}

variable "invoice_failure_handler_function_name" {
  description = "Failure handler Lambda function name"
  type        = string
}

variable "invoice_processor_log_group_name" {
  description = "Invoice processor CloudWatch log group"
  type        = string
}

variable "invoice_failure_handler_log_group_name" {
  description = "Failure handler CloudWatch log group"
  type        = string
}

variable "invoice_records_table_name" {
  description = "Invoice records DynamoDB table name"
  type        = string
}

variable "invoice_failures_table_name" {
  description = "Invoice failures DynamoDB table name"
  type        = string
}

variable "api_id" {
  description = "API Gateway HTTP API ID"
  type        = string
}

variable "api_stage_name" {
  description = "API Gateway stage name"
  type        = string
}
