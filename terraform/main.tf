data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

locals {
  common_tags = {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}

module "sqs" {
  source = "./modules/sqs"

  main_queue_name = "invoice-processing-queue-${var.resource_suffix}"
  dlq_name        = "invoice-processing-dlq-${var.resource_suffix}"

  visibility_timeout_seconds     = 180
  dlq_visibility_timeout_seconds = 60

  message_retention_seconds     = 345600
  dlq_message_retention_seconds = 1209600

  receive_wait_time_seconds = 20
  max_receive_count         = 3
}


module "dynamodb" {
  source = "./modules/dynamodb"

  project_name    = var.project_name
  environment     = var.environment
  resource_suffix = var.resource_suffix

  enable_pitr                 = true
  deletion_protection_enabled = false
}


module "iam" {
  source = "./modules/iam"

  project_name    = var.project_name
  environment     = var.environment
  resource_suffix = var.resource_suffix

  main_queue_arn = module.sqs.main_queue_arn
  dlq_arn        = module.sqs.dlq_arn

  invoice_records_table_arn  = module.dynamodb.invoice_records_table_arn
  invoice_failures_table_arn = module.dynamodb.invoice_failures_table_arn
}


module "lambda" {
  source = "./modules/lambda"

  project_name    = var.project_name
  environment     = var.environment
  resource_suffix = var.resource_suffix

  # SQS Module

  main_queue_arn = module.sqs.main_queue_arn
  dlq_arn        = module.sqs.dlq_arn

  # DynamoDB Module

  invoice_records_table_name  = module.dynamodb.invoice_records_table_name
  invoice_failures_table_name = module.dynamodb.invoice_failures_table_name

  # IAM Module

  invoice_processor_role_arn       = module.iam.invoice_processor_role_arn
  invoice_failure_handler_role_arn = module.iam.invoice_failure_handler_role_arn

  # Lambda Source Code

  processor_source_dir       = "${path.root}/../lambda/invoice-processor"
  failure_handler_source_dir = "${path.root}/../lambda/invoice-failure-handler"

  # Lambda Configuration

  processor_runtime       = "python3.13"
  failure_handler_runtime = "python3.13"

  processor_architecture       = "x86_64"
  failure_handler_architecture = "x86_64"

  log_retention_days  = 14
  maximum_concurrency = 2
  lease_seconds       = 60
  simulate_failures   = var.simulate_failures
}


module "api_gateway" {
  source = "./modules/api-gateway"

  project_name    = var.project_name
  environment     = var.environment
  resource_suffix = var.resource_suffix

  # SQS Module

  main_queue_url = module.sqs.main_queue_url

  # IAM Module

  api_gateway_role_arn = module.iam.api_gateway_role_arn

  # API Gateway Configuration

  route_key  = "POST /invoices"
  stage_name = "$default"

  throttling_rate_limit  = 100
  throttling_burst_limit = 200

  integration_timeout_milliseconds = 10000
  log_retention_days               = 14
}


module "monitoring" {
  source = "./modules/monitoring"

  project_name    = var.project_name
  environment     = var.environment
  resource_suffix = var.resource_suffix
  aws_region      = var.aws_region

  notification_email = var.notification_email

  # SQS Module

  main_queue_name = module.sqs.main_queue_name
  dlq_name        = module.sqs.dlq_name

  # Lambda Module

  invoice_processor_function_name = (
    module.lambda.invoice_processor_function_name
  )

  invoice_failure_handler_function_name = (
    module.lambda.invoice_failure_handler_function_name
  )

  invoice_processor_log_group_name = (
    module.lambda.invoice_processor_log_group_name
  )

  invoice_failure_handler_log_group_name = (
    module.lambda.invoice_failure_handler_log_group_name
  )

  # DynamoDB Module

  invoice_records_table_name = (
    module.dynamodb.invoice_records_table_name
  )

  invoice_failures_table_name = (
    module.dynamodb.invoice_failures_table_name
  )

  # API Gateway Module

  api_id         = module.api_gateway.api_id
  api_stage_name = module.api_gateway.stage_name
}

