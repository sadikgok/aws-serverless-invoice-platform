
locals {
  common_tags = {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
  }

  processor_function_name = "invoice-processor-${var.resource_suffix}"
  failure_function_name   = "invoice-failure-handler-${var.resource_suffix}"
}

# ==================================================
# 1. LAMBDA ZIP PACKAGING
# ==================================================

data "archive_file" "invoice_processor" {
  type        = "zip"
  source_dir  = var.processor_source_dir
  output_path = "${path.module}/invoice-processor-${var.resource_suffix}.zip"
}

data "archive_file" "invoice_failure_handler" {
  type        = "zip"
  source_dir  = var.failure_handler_source_dir
  output_path = "${path.module}/invoice-failure-handler-${var.resource_suffix}.zip"
}

# ==================================================
# 2. CLOUDWATCH LOG GROUPS
# ==================================================

resource "aws_cloudwatch_log_group" "invoice_processor" {
  name              = "/aws/lambda/${local.processor_function_name}"
  retention_in_days = var.log_retention_days

  tags = local.common_tags
}

resource "aws_cloudwatch_log_group" "invoice_failure_handler" {
  name              = "/aws/lambda/${local.failure_function_name}"
  retention_in_days = var.log_retention_days

  tags = local.common_tags
}

# ==================================================
# 3. INVOICE PROCESSOR LAMBDA
# ==================================================

resource "aws_lambda_function" "invoice_processor" {
  function_name = local.processor_function_name

  description = "Processes invoice messages from Amazon SQS"

  role    = var.invoice_processor_role_arn
  runtime = var.processor_runtime
  handler = "lambda_function.lambda_handler"

  architectures = [var.processor_architecture]

  filename         = data.archive_file.invoice_processor.output_path
  source_code_hash = data.archive_file.invoice_processor.output_base64sha256

  memory_size = 128
  timeout     = 30

  environment {
    variables = {
      INVOICE_TABLE     = var.invoice_records_table_name
      LEASE_SECONDS     = tostring(var.lease_seconds)
      SIMULATE_FAILURES = tostring(var.simulate_failures)
    }
  }

  depends_on = [
    aws_cloudwatch_log_group.invoice_processor
  ]

  tags = merge(local.common_tags, {
    Name = local.processor_function_name
  })
}

# ==================================================
# 4. FAILURE HANDLER LAMBDA
# ==================================================

resource "aws_lambda_function" "invoice_failure_handler" {
  function_name = local.failure_function_name

  description = "Processes failed invoices from the dead letter queue"

  role    = var.invoice_failure_handler_role_arn
  runtime = var.failure_handler_runtime
  handler = "lambda_function.lambda_handler"

  architectures = [var.failure_handler_architecture]

  filename         = data.archive_file.invoice_failure_handler.output_path
  source_code_hash = data.archive_file.invoice_failure_handler.output_base64sha256

  memory_size = 128
  timeout     = 10

  environment {
    variables = {
      INVOICE_TABLE = var.invoice_records_table_name
      FAILURE_TABLE = var.invoice_failures_table_name
    }
  }

  depends_on = [
    aws_cloudwatch_log_group.invoice_failure_handler
  ]

  tags = merge(local.common_tags, {
    Name = local.failure_function_name
  })
}

# ==================================================
# 5. MAIN QUEUE EVENT SOURCE MAPPING
# ==================================================

resource "aws_lambda_event_source_mapping" "invoice_processor" {
  event_source_arn = var.main_queue_arn
  function_name    = aws_lambda_function.invoice_processor.arn

  enabled = true

  batch_size                         = 5
  maximum_batching_window_in_seconds = 0

  function_response_types = [
    "ReportBatchItemFailures"
  ]

  scaling_config {
    maximum_concurrency = var.maximum_concurrency
  }
}

# ==================================================
# 6. DLQ EVENT SOURCE MAPPING
# ==================================================

resource "aws_lambda_event_source_mapping" "invoice_failure_handler" {
  event_source_arn = var.dlq_arn
  function_name    = aws_lambda_function.invoice_failure_handler.arn

  enabled = true

  batch_size                         = 5
  maximum_batching_window_in_seconds = 0

  function_response_types = [
    "ReportBatchItemFailures"
  ]

  scaling_config {
    maximum_concurrency = var.maximum_concurrency
  }
}
