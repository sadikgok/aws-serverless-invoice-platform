variable "aws_region" {
  description = "AWS region for the Terraform backend"
  type        = string
  default     = "eu-north-1"
}

variable "project_name" {
  description = "Project name"
  type        = string
  default     = "invoice-platform"
}