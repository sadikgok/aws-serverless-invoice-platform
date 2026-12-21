output "state_bucket_name" {
  description = "Terraform remote state bucket name"
  value       = aws_s3_bucket.terraform_state.id
}

output "state_bucket_arn" {
  description = "Terraform remote state bucket ARN"
  value       = aws_s3_bucket.terraform_state.arn
}

output "aws_region" {
  description = "Terraform backend region"
  value       = var.aws_region
}

output "state_key" {
  description = "Terraform remote state object key"
  value       = "${var.project_name}/dev/terraform.tfstate"
}