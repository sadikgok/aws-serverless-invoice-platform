
import json
import os
import time
import boto3

from decimal import Decimal, InvalidOperation
from botocore.exceptions import ClientError

dynamodb = boto3.resource("dynamodb")

invoice_table = dynamodb.Table(os.environ["INVOICE_TABLE"])
failure_table = dynamodb.Table(os.environ["FAILURE_TABLE"])


def log(event, **kwargs):
    print(json.dumps({"event": event, **kwargs}, default=str))


def parse_message(body):
    try:
        message = json.loads(body)
    except json.JSONDecodeError:
        return "__UNKNOWN__", "__UNKNOWN__", "MALFORMED_JSON"

    if not isinstance(message, dict):
        return "__UNKNOWN__", "__UNKNOWN__", "INVALID_PAYLOAD"

    company_id = message.get("company_id")
    invoice_id = message.get("invoice_id")

    valid_company = (
        isinstance(company_id, str)
        and bool(company_id.strip())
        and len(company_id.encode("utf-8")) <= 2048
        and company_id != "__UNKNOWN__"
    )

    valid_invoice = (
        isinstance(invoice_id, str)
        and bool(invoice_id.strip())
        and len(invoice_id.encode("utf-8")) <= 1024
        and invoice_id != "__UNKNOWN__"
    )

    if not valid_company or not valid_invoice:
        return (
            company_id if valid_company else "__UNKNOWN__",
            invoice_id if valid_invoice else "__UNKNOWN__",
            "INVALID_IDENTITY"
        )

    return company_id, invoice_id, "INVOICE_DLQ"


def get_invoice(company_id, invoice_id):
    return invoice_table.get_item(
        Key={
            "company_id": company_id,
            "invoice_id": invoice_id
        },
        ConsistentRead=True
    ).get("Item", {})


def archive_failure(record):
    body = record["body"]
    failure_id = record["messageId"]

    company_id, invoice_id, failure_type = parse_message(body)

    invoice = {}

    if failure_type == "INVOICE_DLQ":
        invoice = get_invoice(company_id, invoice_id)

    item = {
        "company_id": company_id,
        "failure_id": failure_id,
        "invoice_id": invoice_id,
        "original_message": body,
        "failure_type": failure_type,
        "error_message": invoice.get(
            "error_message",
            "Original processing error unavailable"
        ),
        "attempts": invoice.get("attempts", 0),
        "invoice_status_at_archive": invoice.get("status", "UNKNOWN"),
        "failed_at": int(time.time()),
        "dlq_arn": record.get("eventSourceARN", ""),
        "source_queue": record.get("attributes", {}).get(
            "DeadLetterQueueSourceArn", "UNKNOWN"
        ),
        "replay_status": "NOT_REPLAYED",
        "replay_count": 0,
        "archive_status": "ARCHIVED"
    }

    try:
        failure_table.put_item(
            Item=item,
            ConditionExpression="attribute_not_exists(company_id)"
        )

        log(
            "FAILURE_ARCHIVED",
            invoice_id=invoice_id,
            failure_id=failure_id,
            failure_type=failure_type
        )

    except ClientError as error:
        if error.response["Error"]["Code"] != "ConditionalCheckFailedException":
            raise

        existing = failure_table.get_item(
            Key={
                "company_id": company_id,
                "failure_id": failure_id
            },
            ConsistentRead=True
        ).get("Item", {})

        if existing.get("original_message") != body:
            raise RuntimeError("Archive identity conflict")

        log(
            "FAILURE_ALREADY_ARCHIVED",
            invoice_id=invoice_id,
            failure_id=failure_id
        )


def fail_timed_out_invoice(invoice, failure_id):
    """Mark an invoice as FAILED when its worker never released the lock."""
    now = int(time.time())

    if invoice.get("lease_until", 0) > now:
        # A worker may still be running. Retry this DLQ message later.
        raise RuntimeError("Invoice is still locked by an active worker")

    invoice_table.update_item(
        Key={
            "company_id": invoice["company_id"],
            "invoice_id": invoice["invoice_id"]
        },
        UpdateExpression=(
            "SET #s = :failed, "
            "failed_at = :now, "
            "updated_at = :now, "
            "last_failure_id = :failure_id, "
            "error_message = if_not_exists(error_message, :error) "
            "REMOVE processing_token, lease_until"
        ),
        ConditionExpression=(
            "#s = :processing "
            "AND processing_token = :token "
            "AND lease_until <= :now"
        ),
        ExpressionAttributeNames={
            "#s": "status"
        },
        ExpressionAttributeValues={
            ":failed": "FAILED",
            ":processing": "PROCESSING",
            ":token": invoice["processing_token"],
            ":now": now,
            ":failure_id": failure_id,
            ":error": "Processing timed out before completion"
        }
    )

    log(
        "INVOICE_MARKED_FAILED",
        invoice_id=invoice["invoice_id"],
        failure_id=failure_id,
        reason="LEASE_EXPIRED"
    )

    return "STATE_UPDATED"


def update_invoice_failure_state(record):
    body = record["body"]
    failure_id = record["messageId"]

    company_id, invoice_id, failure_type = parse_message(body)

    if failure_type != "INVOICE_DLQ":
        return "SKIPPED_INVALID_MESSAGE"

    message = json.loads(body)

    try:
        amount = Decimal(str(message.get("amount")))
    except (InvalidOperation, ValueError, TypeError):
        return "SKIPPED_INVALID_PAYLOAD"

    currency = message.get("currency")

    if (
        not amount.is_finite()
        or amount <= 0
        or not isinstance(currency, str)
        or not currency.strip()
    ):
        return "SKIPPED_INVALID_PAYLOAD"

    invoice = get_invoice(company_id, invoice_id)

    if not invoice:
        return "SKIPPED_INVOICE_NOT_FOUND"

    if (
        invoice.get("amount") != amount
        or invoice.get("currency") != currency
    ):
        return "SKIPPED_PAYLOAD_CONFLICT"

    status = invoice.get("status")

    if status == "PROCESSED":
        return "SKIPPED_ALREADY_PROCESSED"

    if status == "PROCESSING":
        return fail_timed_out_invoice(invoice, failure_id)

    if status == "FAILED":
        if invoice.get("last_failure_id") == failure_id:
            return "STATE_UPDATED"
        return "SKIPPED_ALREADY_FAILED"

    if status != "RETRYABLE":
        return "SKIPPED_UNKNOWN_STATE"

    now = int(time.time())

    invoice_table.update_item(
        Key={
            "company_id": company_id,
            "invoice_id": invoice_id
        },
        UpdateExpression=(
            "SET #s = :failed, "
            "failed_at = :now, "
            "updated_at = :now, "
            "last_failure_id = :failure_id"
        ),
        ConditionExpression=(
            "#s = :retryable "
            "AND amount = :amount "
            "AND currency = :currency "
            "AND updated_at = :previous_update "
            "AND attempts = :previous_attempts "
            "AND attribute_not_exists(processing_token)"
        ),
        ExpressionAttributeNames={
            "#s": "status"
        },
        ExpressionAttributeValues={
            ":failed": "FAILED",
            ":retryable": "RETRYABLE",
            ":now": now,
            ":failure_id": failure_id,
            ":amount": amount,
            ":currency": currency,
            ":previous_update": invoice["updated_at"],
            ":previous_attempts": invoice["attempts"]
        }
    )

    log(
        "INVOICE_MARKED_FAILED",
        invoice_id=invoice_id,
        failure_id=failure_id
    )

    return "STATE_UPDATED"


def update_archive_result(record, result):
    company_id, invoice_id, _ = parse_message(record["body"])
    failure_id = record["messageId"]

    failure_table.update_item(
        Key={
            "company_id": company_id,
            "failure_id": failure_id
        },
        UpdateExpression=(
            "SET state_update_result = "
            "if_not_exists(state_update_result, :result), "
            "state_checked_at = "
            "if_not_exists(state_checked_at, :now)"
        ),
        ConditionExpression="attribute_exists(company_id)",
        ExpressionAttributeValues={
            ":result": result,
            ":now": int(time.time())
        }
    )

    log(
        "FAILURE_HANDLING_COMPLETED",
        invoice_id=invoice_id,
        failure_id=failure_id,
        state_update_result=result
    )


def lambda_handler(event, context):
    batch_item_failures = []

    for record in event["Records"]:
        message_id = record["messageId"]

        try:
            archive_failure(record)

            company_id, invoice_id, _ = parse_message(record["body"])

            existing = failure_table.get_item(
                Key={
                    "company_id": company_id,
                    "failure_id": message_id
                },
                ConsistentRead=True
            ).get("Item", {})

            if "state_update_result" in existing:
                log(
                    "FAILURE_ALREADY_HANDLED",
                    invoice_id=invoice_id,
                    failure_id=message_id
                )
                continue

            result = update_invoice_failure_state(record)
            update_archive_result(record, result)

        except Exception as error:
            log(
                "FAILURE_HANDLING_ERROR",
                message_id=message_id,
                error_type=type(error).__name__
            )

            batch_item_failures.append({
                "itemIdentifier": message_id
            })

    return {
        "batchItemFailures": batch_item_failures
    }
