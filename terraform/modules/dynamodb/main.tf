
locals {
  common_tags = {
    Project     = var.project_name
    Environment = var.environment
    ManagedBy   = "Terraform"
  }
}

# Invoice Records Table

resource "aws_dynamodb_table" "invoice_records" {
  name         = "invoice-records-${var.resource_suffix}"
  billing_mode = "PAY_PER_REQUEST"

  hash_key  = "company_id"
  range_key = "invoice_id"

  attribute {
    name = "company_id"
    type = "S"
  }

  attribute {
    name = "invoice_id"
    type = "S"
  }

  point_in_time_recovery {
    enabled = var.enable_pitr
  }

  deletion_protection_enabled = var.deletion_protection_enabled

  tags = merge(local.common_tags, {
    Name = "invoice-records-${var.resource_suffix}"
  })
}

# Invoice Failures Table

resource "aws_dynamodb_table" "invoice_failures" {
  name         = "invoice-failures-${var.resource_suffix}"
  billing_mode = "PAY_PER_REQUEST"

  hash_key  = "company_id"
  range_key = "failure_id"

  attribute {
    name = "company_id"
    type = "S"
  }

  attribute {
    name = "failure_id"
    type = "S"
  }

  point_in_time_recovery {
    enabled = var.enable_pitr
  }

  deletion_protection_enabled = var.deletion_protection_enabled

  tags = merge(local.common_tags, {
    Name = "invoice-failures-${var.resource_suffix}"
  })
}
