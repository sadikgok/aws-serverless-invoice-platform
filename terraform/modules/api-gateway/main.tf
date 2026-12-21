
locals {
  api_name = "invoice-api-${var.resource_suffix}"

  common_tags = {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}

# ==================================================
# 1. HTTP API
# ==================================================

resource "aws_apigatewayv2_api" "invoice_api" {
  name          = local.api_name
  protocol_type = "HTTP"

  description = "Serverless invoice processing HTTP API"

  tags = merge(local.common_tags, {
    Name = local.api_name
  })
}

# ==================================================
# 2. DIRECT SQS INTEGRATION
# ==================================================

resource "aws_apigatewayv2_integration" "sqs" {
  api_id = aws_apigatewayv2_api.invoice_api.id

  integration_type    = "AWS_PROXY"
  integration_subtype = "SQS-SendMessage"

  credentials_arn = var.api_gateway_role_arn

  payload_format_version = "1.0"
  timeout_milliseconds   = var.integration_timeout_milliseconds

  request_parameters = {
    QueueUrl    = var.main_queue_url
    MessageBody = "$request.body"
  }
}

# ==================================================
# 3. POST ROUTE WITH IAM AUTHORIZATION
# ==================================================

resource "aws_apigatewayv2_route" "submit_invoice" {
  api_id = aws_apigatewayv2_api.invoice_api.id

  route_key = var.route_key

  authorization_type = "AWS_IAM"

  target = "integrations/${aws_apigatewayv2_integration.sqs.id}"
}

# ==================================================
# 4. CLOUDWATCH ACCESS LOG GROUP
# ==================================================

resource "aws_cloudwatch_log_group" "api_gateway" {
  name              = "/aws/apigateway/${local.api_name}"
  retention_in_days = var.log_retention_days

  tags = local.common_tags
}

# ==================================================
# 5. API GATEWAY STAGE
# ==================================================

resource "aws_apigatewayv2_stage" "default" {
  api_id = aws_apigatewayv2_api.invoice_api.id

  name        = var.stage_name
  auto_deploy = true

  default_route_settings {
    throttling_rate_limit    = var.throttling_rate_limit
    throttling_burst_limit   = var.throttling_burst_limit
    detailed_metrics_enabled = true
  }

  access_log_settings {
    destination_arn = aws_cloudwatch_log_group.api_gateway.arn

    format = jsonencode({
      requestId               = "$context.requestId"
      sourceIp                = "$context.identity.sourceIp"
      requestTime             = "$context.requestTime"
      httpMethod              = "$context.httpMethod"
      routeKey                = "$context.routeKey"
      status                  = "$context.status"
      protocol                = "$context.protocol"
      responseLength          = "$context.responseLength"
      responseLatency         = "$context.responseLatency"
      integrationLatency      = "$context.integrationLatency"
      integrationErrorMessage = "$context.integrationErrorMessage"
    })
  }

  tags = local.common_tags
}

