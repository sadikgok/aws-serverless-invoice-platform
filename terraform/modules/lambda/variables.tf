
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

variable "invoice_records_table_name" {
  description = "Name of the invoice records table"
  type        = string
}

variable "invoice_failures_table_name" {
  description = "Name of the invoice failures table"
  type        = string
}

variable "invoice_processor_role_arn" {
  description = "Invoice processor execution role ARN"
  type        = string
}

variable "invoice_failure_handler_role_arn" {
  description = "Failure handler execution role ARN"
  type        = string
}

variable "processor_source_dir" {
  description = "Source directory of the invoice processor"
  type        = string
}

variable "failure_handler_source_dir" {
  description = "Source directory of the failure handler"
  type        = string
}

variable "processor_runtime" {
  description = "Invoice processor Lambda runtime"
  type        = string
  default     = "python3.13"
}

variable "failure_handler_runtime" {
  description = "Failure handler Lambda runtime"
  type        = string
  default     = "python3.13"
}

variable "processor_architecture" {
  description = "Invoice processor architecture"
  type        = string
  default     = "x86_64"
}

variable "failure_handler_architecture" {
  description = "Failure handler architecture"
  type        = string
  default     = "x86_64"
}

variable "log_retention_days" {
  description = "CloudWatch log retention period"
  type        = number
  default     = 14
}

variable "maximum_concurrency" {
  description = "Maximum concurrency per event source mapping"
  type        = number
  default     = 2
}

variable "lease_seconds" {
  description = "Invoice processing lock lease duration"
  type        = number
  default     = 60
}

variable "simulate_failures" {
  description = "Enable simulated failures for test invoices INV-10003 and INV-10004"
  type        = bool
  default     = false
}
