
data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

data "aws_partition" "current" {}

locals {
  common_tags = {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
  }

  processor_function_name = "invoice-processor-${var.resource_suffix}"
  failure_function_name   = "invoice-failure-handler-${var.resource_suffix}"

  logs_arn_prefix = "arn:${data.aws_partition.current.partition}:logs:${data.aws_region.current.region}:${data.aws_caller_identity.current.account_id}"
}

# ==================================================
# 1. LAMBDA TRUST POLICY
# ==================================================

data "aws_iam_policy_document" "lambda_assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

# ==================================================
# 2. INVOICE PROCESSOR EXECUTION ROLE
# ==================================================

resource "aws_iam_role" "invoice_processor" {
  name = "invoice-processor-role-${var.resource_suffix}"

  assume_role_policy = data.aws_iam_policy_document.lambda_assume_role.json

  tags = merge(local.common_tags, {
    Name = "invoice-processor-role-${var.resource_suffix}"
  })
}

resource "aws_iam_role_policy" "invoice_processor" {
  name = "invoice-processor-policy-${var.resource_suffix}"
  role = aws_iam_role.invoice_processor.id

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid    = "ConsumeMainQueue"
        Effect = "Allow"

        Action = [
          "sqs:ReceiveMessage",
          "sqs:DeleteMessage",
          "sqs:GetQueueAttributes"
        ]

        Resource = var.main_queue_arn
      },
      {
        Sid    = "ManageInvoiceRecords"
        Effect = "Allow"

        Action = [
          "dynamodb:GetItem",
          "dynamodb:PutItem",
          "dynamodb:UpdateItem"
        ]

        Resource = var.invoice_records_table_arn
      },
      {
        Sid    = "CreateLogGroup"
        Effect = "Allow"

        Action = [
          "logs:CreateLogGroup"
        ]

        Resource = "${local.logs_arn_prefix}:log-group:/aws/lambda/${local.processor_function_name}"
      },
      {
        Sid    = "WriteFunctionLogs"
        Effect = "Allow"

        Action = [
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]

        Resource = "${local.logs_arn_prefix}:log-group:/aws/lambda/${local.processor_function_name}:*"
      }
    ]
  })
}

# ==================================================
# 3. FAILURE HANDLER EXECUTION ROLE
# ==================================================

resource "aws_iam_role" "invoice_failure_handler" {
  name = "invoice-failure-handler-role-${var.resource_suffix}"

  assume_role_policy = data.aws_iam_policy_document.lambda_assume_role.json

  tags = merge(local.common_tags, {
    Name = "invoice-failure-handler-role-${var.resource_suffix}"
  })
}

resource "aws_iam_role_policy" "invoice_failure_handler" {
  name = "invoice-failure-handler-policy-${var.resource_suffix}"
  role = aws_iam_role.invoice_failure_handler.id

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid    = "ConsumeDeadLetterQueue"
        Effect = "Allow"

        Action = [
          "sqs:ReceiveMessage",
          "sqs:DeleteMessage",
          "sqs:GetQueueAttributes"
        ]

        Resource = var.dlq_arn
      },
      {
        Sid    = "ManageInvoiceFailureState"
        Effect = "Allow"

        Action = [
          "dynamodb:GetItem",
          "dynamodb:UpdateItem"
        ]

        Resource = var.invoice_records_table_arn
      },
      {
        Sid    = "ManageFailureArchive"
        Effect = "Allow"

        Action = [
          "dynamodb:GetItem",
          "dynamodb:PutItem",
          "dynamodb:UpdateItem"
        ]

        Resource = var.invoice_failures_table_arn
      },
      {
        Sid    = "CreateLogGroup"
        Effect = "Allow"

        Action = [
          "logs:CreateLogGroup"
        ]

        Resource = "${local.logs_arn_prefix}:log-group:/aws/lambda/${local.failure_function_name}"
      },
      {
        Sid    = "WriteFunctionLogs"
        Effect = "Allow"

        Action = [
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]

        Resource = "${local.logs_arn_prefix}:log-group:/aws/lambda/${local.failure_function_name}:*"
      }
    ]
  })
}

# ==================================================
# 4. API GATEWAY TRUST POLICY
# ==================================================

data "aws_iam_policy_document" "api_gateway_assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["apigateway.amazonaws.com"]
    }
  }
}

# ==================================================
# 5. API GATEWAY EXECUTION ROLE
# ==================================================

resource "aws_iam_role" "api_gateway" {
  name = "invoice-api-gateway-role-${var.resource_suffix}"

  assume_role_policy = data.aws_iam_policy_document.api_gateway_assume_role.json

  tags = merge(local.common_tags, {
    Name = "invoice-api-gateway-role-${var.resource_suffix}"
  })
}

resource "aws_iam_role_policy" "api_gateway" {
  name = "invoice-api-gateway-policy-${var.resource_suffix}"
  role = aws_iam_role.api_gateway.id

  policy = jsonencode({
    Version = "2012-10-17"

    Statement = [
      {
        Sid    = "SendInvoiceToMainQueue"
        Effect = "Allow"

        Action = [
          "sqs:SendMessage"
        ]

        Resource = var.main_queue_arn
      }
    ]
  })
}
