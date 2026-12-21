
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

variable "main_queue_url" {
  description = "URL of the main SQS queue"
  type        = string
}

variable "api_gateway_role_arn" {
  description = "API Gateway execution role ARN"
  type        = string
}

variable "route_key" {
  description = "HTTP API route key"
  type        = string
  default     = "POST /invoices"
}

variable "stage_name" {
  description = "API Gateway stage name"
  type        = string
  default     = "$default"
}

variable "throttling_rate_limit" {
  description = "API requests per second"
  type        = number
  default     = 100
}

variable "throttling_burst_limit" {
  description = "API burst capacity"
  type        = number
  default     = 200
}

variable "integration_timeout_milliseconds" {
  description = "Integration timeout in milliseconds"
  type        = number
  default     = 10000
}

variable "log_retention_days" {
  description = "CloudWatch log retention period"
  type        = number
  default     = 14
}

