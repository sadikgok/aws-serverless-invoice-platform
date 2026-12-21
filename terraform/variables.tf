variable "aws_region" {
  description = "AWS deployment region"
  type        = string
  default     = "eu-north-1"
}

variable "project_name" {
  description = "Project name"
  type        = string
  default     = "invoice-platform"
}

variable "environment" {
  description = "Deployment environment"
  type        = string
  default     = "dev"
}

variable "resource_suffix" {
  description = "Suffix for Terraform-managed resources"
  type        = string
  default     = "tf"
}

variable "notification_email" {
  description = "Email address for CloudWatch alarm notifications"
  type        = string
}