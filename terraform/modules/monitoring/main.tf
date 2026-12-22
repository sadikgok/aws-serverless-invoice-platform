
locals {
  common_tags = {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
  }

  metric_namespace = "InvoicePlatform-${var.resource_suffix}"
  metric_name      = "InvoiceProcessingFailures"

  archived_metric_name = "InvoiceArchivedFailures"

  dashboard_name = "InvoicePlatform-Operations-${var.resource_suffix}"
  sns_topic_name = "invoice-platform-alerts-${var.resource_suffix}"
}

# ==================================================
# 1. SNS TOPIC
# ==================================================

resource "aws_sns_topic" "alerts" {
  name = local.sns_topic_name

  tags = local.common_tags
}

# ==================================================
# 2. SNS EMAIL SUBSCRIPTION
# ==================================================

resource "aws_sns_topic_subscription" "email" {
  topic_arn = aws_sns_topic.alerts.arn

  protocol = "email"
  endpoint = var.notification_email
}


# ==================================================
# 3. CLOUDWATCH METRIC FILTER
# ==================================================

resource "aws_cloudwatch_log_metric_filter" "invoice_failures" {
  name = "invoice-processing-failures-${var.resource_suffix}"

  log_group_name = var.invoice_processor_log_group_name

  pattern = "{ $.event = \"INVOICE_PROCESSING_FAILED\" }"

  metric_transformation {
    name          = local.metric_name
    namespace     = local.metric_namespace
    value         = "1"
    default_value = 0
    unit          = "Count"
  }
}


# ==================================================
# 4. CUSTOM INVOICE FAILURE ALARM
# ==================================================

resource "aws_cloudwatch_metric_alarm" "invoice_failures" {
  alarm_name = "invoice-processing-failures-${var.resource_suffix}"

  alarm_description = "One or more invoice processing failures detected"

  namespace   = local.metric_namespace
  metric_name = local.metric_name

  statistic = "Sum"
  period    = 60

  evaluation_periods  = 1
  datapoints_to_alarm = 1

  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"

  treat_missing_data = "notBreaching"

  alarm_actions = [aws_sns_topic.alerts.arn]

  depends_on = [
    aws_cloudwatch_log_metric_filter.invoice_failures
  ]

  tags = local.common_tags
}

# ==================================================
# 5. SQS OLDEST MESSAGE AGE ALARM
# ==================================================

resource "aws_cloudwatch_metric_alarm" "queue_age" {
  alarm_name = "invoice-queue-age-${var.resource_suffix}"

  alarm_description = "Oldest invoice message is waiting more than 300 seconds"

  namespace   = "AWS/SQS"
  metric_name = "ApproximateAgeOfOldestMessage"

  dimensions = {
    QueueName = var.main_queue_name
  }

  statistic = "Maximum"
  period    = 60

  evaluation_periods  = 3
  datapoints_to_alarm = 2

  threshold           = 300
  comparison_operator = "GreaterThanThreshold"

  treat_missing_data = "notBreaching"

  alarm_actions = [aws_sns_topic.alerts.arn]

  tags = local.common_tags
}

# ==================================================
# 6. LAMBDA ERRORS ALARM
# ==================================================

resource "aws_cloudwatch_metric_alarm" "lambda_errors" {
  alarm_name = "invoice-lambda-errors-${var.resource_suffix}"

  alarm_description = "Invoice processor Lambda invocation errors detected"

  namespace   = "AWS/Lambda"
  metric_name = "Errors"

  dimensions = {
    FunctionName = var.invoice_processor_function_name
  }

  statistic = "Sum"
  period    = 60

  evaluation_periods  = 1
  datapoints_to_alarm = 1

  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"

  treat_missing_data = "notBreaching"

  alarm_actions = [aws_sns_topic.alerts.arn]

  tags = local.common_tags
}

# ==================================================
# 7. LAMBDA THROTTLES ALARM
# ==================================================

resource "aws_cloudwatch_metric_alarm" "lambda_throttles" {
  alarm_name = "invoice-lambda-throttles-${var.resource_suffix}"

  alarm_description = "Invoice processor Lambda throttling detected"

  namespace   = "AWS/Lambda"
  metric_name = "Throttles"

  dimensions = {
    FunctionName = var.invoice_processor_function_name
  }

  statistic = "Sum"
  period    = 60

  evaluation_periods  = 1
  datapoints_to_alarm = 1

  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"

  treat_missing_data = "notBreaching"

  alarm_actions = [aws_sns_topic.alerts.arn]

  tags = local.common_tags
}

# ==================================================
# 8. DEAD LETTER QUEUE ALARM
# ==================================================

resource "aws_cloudwatch_metric_alarm" "dlq_messages" {
  alarm_name = "invoice-dlq-messages-${var.resource_suffix}"

  alarm_description = "DLQ messages are not being drained by the failure handler"

  namespace   = "AWS/SQS"
  metric_name = "ApproximateNumberOfMessagesVisible"

  dimensions = {
    QueueName = var.dlq_name
  }

  statistic = "Maximum"
  period    = 60

  evaluation_periods  = 2
  datapoints_to_alarm = 2

  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"

  treat_missing_data = "notBreaching"

  alarm_actions = [aws_sns_topic.alerts.arn]

  tags = local.common_tags
}


# ==================================================
# 9. ARCHIVED INVOICE FAILURE METRIC AND ALARM
# ==================================================

# The failure handler drains the DLQ within seconds, so queue depth alone
# does not show that an invoice has permanently failed.

resource "aws_cloudwatch_log_metric_filter" "archived_failures" {
  name = "invoice-archived-failures-${var.resource_suffix}"

  log_group_name = var.invoice_failure_handler_log_group_name

  pattern = "{ $.event = \"FAILURE_ARCHIVED\" }"

  metric_transformation {
    name          = local.archived_metric_name
    namespace     = local.metric_namespace
    value         = "1"
    default_value = 0
    unit          = "Count"
  }
}

resource "aws_cloudwatch_metric_alarm" "archived_failures" {
  alarm_name = "invoice-archived-failures-${var.resource_suffix}"

  alarm_description = "One or more invoices permanently failed and were archived from the DLQ"

  namespace   = local.metric_namespace
  metric_name = local.archived_metric_name

  statistic = "Sum"
  period    = 60

  evaluation_periods  = 1
  datapoints_to_alarm = 1

  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"

  treat_missing_data = "notBreaching"

  alarm_actions = [aws_sns_topic.alerts.arn]

  depends_on = [
    aws_cloudwatch_log_metric_filter.archived_failures
  ]

  tags = local.common_tags
}


# ==================================================
# 10. CLOUDWATCH DASHBOARD
# ==================================================

resource "aws_cloudwatch_dashboard" "operations" {
  dashboard_name = local.dashboard_name

  dashboard_body = jsonencode({
    widgets = [

      # ROW 1 - API GATEWAY

      {
        type   = "metric"
        x      = 0
        y      = 0
        width  = 8
        height = 6

        properties = {
          title  = "API Gateway - Requests"
          region = var.aws_region
          period = 60
          stat   = "Sum"
          view   = "timeSeries"

          metrics = [
            ["AWS/ApiGateway", "Count",
              "ApiId", var.api_id,
            "Stage", var.api_stage_name]
          ]
        }
      },

      {
        type   = "metric"
        x      = 8
        y      = 0
        width  = 8
        height = 6

        properties = {
          title  = "API Gateway - Errors"
          region = var.aws_region
          period = 60
          stat   = "Sum"
          view   = "timeSeries"

          metrics = [
            ["AWS/ApiGateway", "4xx",
              "ApiId", var.api_id,
            "Stage", var.api_stage_name],

            ["AWS/ApiGateway", "5xx",
              "ApiId", var.api_id,
            "Stage", var.api_stage_name]
          ]
        }
      },

      {
        type   = "metric"
        x      = 16
        y      = 0
        width  = 8
        height = 6

        properties = {
          title  = "API Gateway - Latency"
          region = var.aws_region
          period = 60
          stat   = "Average"
          view   = "timeSeries"

          metrics = [
            ["AWS/ApiGateway", "Latency",
              "ApiId", var.api_id,
            "Stage", var.api_stage_name],

            ["AWS/ApiGateway", "IntegrationLatency",
              "ApiId", var.api_id,
            "Stage", var.api_stage_name]
          ]
        }
      },

      # ROW 2 - SQS

      {
        type   = "metric"
        x      = 0
        y      = 6
        width  = 8
        height = 6

        properties = {
          title  = "SQS - Main Queue Backlog"
          region = var.aws_region
          period = 60
          stat   = "Maximum"
          view   = "timeSeries"

          metrics = [
            ["AWS/SQS",
              "ApproximateNumberOfMessagesVisible",
            "QueueName", var.main_queue_name],

            ["AWS/SQS",
              "ApproximateNumberOfMessagesNotVisible",
            "QueueName", var.main_queue_name]
          ]
        }
      },

      {
        type   = "metric"
        x      = 8
        y      = 6
        width  = 8
        height = 6

        properties = {
          title  = "SQS - Oldest Message Age"
          region = var.aws_region
          period = 60
          stat   = "Maximum"
          view   = "timeSeries"

          metrics = [
            ["AWS/SQS",
              "ApproximateAgeOfOldestMessage",
            "QueueName", var.main_queue_name]
          ]
        }
      },

      {
        type   = "metric"
        x      = 16
        y      = 6
        width  = 8
        height = 6

        properties = {
          title  = "SQS - Dead Letter Queue"
          region = var.aws_region
          period = 60
          stat   = "Maximum"
          view   = "timeSeries"

          metrics = [
            ["AWS/SQS",
              "ApproximateNumberOfMessagesVisible",
            "QueueName", var.dlq_name]
          ]
        }
      },

      # ROW 3 - LAMBDA

      {
        type   = "metric"
        x      = 0
        y      = 12
        width  = 8
        height = 6

        properties = {
          title  = "Lambda - Invocations"
          region = var.aws_region
          period = 60
          stat   = "Sum"
          view   = "timeSeries"

          metrics = [
            ["AWS/Lambda", "Invocations",
              "FunctionName",
            var.invoice_processor_function_name],

            ["AWS/Lambda", "Invocations",
              "FunctionName",
            var.invoice_failure_handler_function_name]
          ]
        }
      },

      {
        type   = "metric"
        x      = 8
        y      = 12
        width  = 8
        height = 6

        properties = {
          title  = "Lambda - Errors and Throttles"
          region = var.aws_region
          period = 60
          stat   = "Sum"
          view   = "timeSeries"

          metrics = [
            ["AWS/Lambda", "Errors",
              "FunctionName",
            var.invoice_processor_function_name],

            ["AWS/Lambda", "Throttles",
              "FunctionName",
            var.invoice_processor_function_name],

            ["AWS/Lambda", "Errors",
              "FunctionName",
            var.invoice_failure_handler_function_name]
          ]
        }
      },

      {
        type   = "metric"
        x      = 16
        y      = 12
        width  = 8
        height = 6

        properties = {
          title  = "Lambda - Duration and Concurrency"
          region = var.aws_region
          period = 60
          view   = "timeSeries"

          metrics = [
            ["AWS/Lambda", "Duration",
              "FunctionName",
              var.invoice_processor_function_name,
              {
                stat  = "Average"
                yAxis = "left"
            }],

            ["AWS/Lambda", "ConcurrentExecutions",
              "FunctionName",
              var.invoice_processor_function_name,
              {
                stat  = "Maximum"
                yAxis = "right"
            }]
          ]
        }
      },

      # ROW 4 - DYNAMODB AND CUSTOM METRICS

      {
        type   = "metric"
        x      = 0
        y      = 18
        width  = 8
        height = 6

        properties = {
          title  = "DynamoDB - Consumed Capacity"
          region = var.aws_region
          period = 60
          stat   = "Sum"
          view   = "timeSeries"

          metrics = [
            ["AWS/DynamoDB",
              "ConsumedReadCapacityUnits",
              "TableName",
            var.invoice_records_table_name],

            ["AWS/DynamoDB",
              "ConsumedWriteCapacityUnits",
              "TableName",
            var.invoice_records_table_name],

            ["AWS/DynamoDB",
              "ConsumedWriteCapacityUnits",
              "TableName",
            var.invoice_failures_table_name]
          ]
        }
      },

      {
        type   = "metric"
        x      = 8
        y      = 18
        width  = 8
        height = 6

        properties = {
          title  = "DynamoDB - Throttled Requests"
          region = var.aws_region
          period = 60
          stat   = "Sum"
          view   = "timeSeries"

          metrics = [
            ["AWS/DynamoDB", "ThrottledRequests",
              "TableName",
              var.invoice_records_table_name,
            "Operation", "PutItem"],

            ["AWS/DynamoDB", "ThrottledRequests",
              "TableName",
              var.invoice_records_table_name,
            "Operation", "UpdateItem"],

            ["AWS/DynamoDB", "ThrottledRequests",
              "TableName",
              var.invoice_records_table_name,
            "Operation", "GetItem"],

            ["AWS/DynamoDB", "ThrottledRequests",
              "TableName",
              var.invoice_failures_table_name,
            "Operation", "PutItem"]
          ]
        }
      },

      {
        type   = "metric"
        x      = 16
        y      = 18
        width  = 8
        height = 6

        properties = {
          title  = "Application - Invoice Failures"
          region = var.aws_region
          period = 60
          stat   = "Sum"
          view   = "timeSeries"

          metrics = [
            [local.metric_namespace, local.metric_name],
            [local.metric_namespace, local.archived_metric_name]
          ]
        }
      }
    ]
  })
}
