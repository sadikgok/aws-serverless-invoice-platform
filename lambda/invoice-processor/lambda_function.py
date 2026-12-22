
import json
import time
import uuid
import boto3
import os

from decimal import Decimal
from botocore.exceptions import ClientError


dynamodb = boto3.resource("dynamodb")
table = dynamodb.Table(os.environ["INVOICE_TABLE"])

LEASE_SECONDS = int(os.environ.get("LEASE_SECONDS", "60"))

# Test-only switch, set from Terraform. Keep it off outside failure tests.
SIMULATE_FAILURES = (
    os.environ.get("SIMULATE_FAILURES", "false").lower() == "true"
)


# 1. Structured logging
def log(event, **kwargs):
    print(json.dumps({
        "event": event,
        **kwargs
    }, default=str))


# 2. Acquire processing lock
def acquire_lock(invoice, token):

    now = int(time.time())

    key = {
        "company_id": invoice["company_id"],
        "invoice_id": invoice["invoice_id"]
    }

    try:
        table.put_item(
            Item={
                **key,
                "amount": invoice["amount"],
                "currency": invoice["currency"],
                "status": "PROCESSING",
                "processing_token": token,
                "lease_until": now + LEASE_SECONDS,
                "attempts": 1,
                "created_at": now,
                "updated_at": now
            },
            ConditionExpression=(
                "attribute_not_exists(company_id)"
            )
        )

        return "ACQUIRED"

    except ClientError as error:

        if error.response["Error"]["Code"] != \
                "ConditionalCheckFailedException":
            raise

    # Invoice already exists
    response = table.get_item(
        Key=key,
        ConsistentRead=True
    )

    item = response.get("Item")

    if not item:
        return "BUSY"

    # Detect conflicting invoice payloads
    if (
        item.get("amount") != invoice["amount"]
        or item.get("currency") != invoice["currency"]
    ):
        return "CONFLICT"

    status = item.get("status")

    if status == "PROCESSED":
        return "DUPLICATE"

    if status == "FAILED":
        return "TERMINAL"

    now = int(time.time())

    if (
        status == "PROCESSING"
        and item.get("lease_until", 0) > now
    ):
        return "BUSY"

    # Recover expired lock or retryable invoice
    try:
        table.update_item(
            Key=key,
            UpdateExpression=(
                "SET #s = :processing, "
                "processing_token = :token, "
                "lease_until = :lease, "
                "updated_at = :now "
                "ADD attempts :one"
            ),
            ConditionExpression=(
                "#s = :retryable OR "
                "(#s = :processing "
                "AND lease_until <= :now)"
            ),
            ExpressionAttributeNames={
                "#s": "status"
            },
            ExpressionAttributeValues={
                ":processing": "PROCESSING",
                ":retryable": "RETRYABLE",
                ":token": token,
                ":lease": now + LEASE_SECONDS,
                ":now": now,
                ":one": 1
            }
        )

        return "RECOVERED"

    except ClientError as error:

        if error.response["Error"]["Code"] == \
                "ConditionalCheckFailedException":
            return "BUSY"

        raise


# 3. Failure simulation, used only for retry and DLQ tests
def simulate_failure(invoice, attempts):

    invoice_id = invoice["invoice_id"]

    # Temporary failure: succeeds on the second attempt
    if invoice_id == "INV-10003" and attempts == 1:

        log(
            "SIMULATED_TRANSIENT_FAILURE",
            invoice_id=invoice_id,
            attempts=attempts
        )

        raise RuntimeError(
            "ERP API temporarily unavailable: HTTP 503"
        )

    # Persistent failure: ends up in the DLQ
    if invoice_id == "INV-10004":

        log(
            "SIMULATED_PERSISTENT_FAILURE",
            invoice_id=invoice_id,
            attempts=attempts
        )

        raise RuntimeError(
            "ERP API remains unavailable: HTTP 503"
        )


# Business processing. A real ERP integration would be called here.
def process_invoice(invoice, attempts):

    if SIMULATE_FAILURES:
        simulate_failure(invoice, attempts)

    log(
        "BUSINESS_PROCESSING",
        invoice_id=invoice["invoice_id"],
        company_id=invoice["company_id"],
        amount=invoice["amount"],
        attempts=attempts
    )


# 4. Complete or release processing lock
def update_status(key, token, status, error_message=""):

    now = int(time.time())

    values = {
        ":status": status,
        ":processing": "PROCESSING",
        ":token": token,
        ":now": now
    }

    expression = (
        "SET #s = :status, updated_at = :now"
    )

    if status == "PROCESSED":

        expression += (
            ", processed_at = :now "
            "REMOVE processing_token, "
            "lease_until, error_message"
        )

    else:

        expression += (
            ", error_message = :error "
            "REMOVE processing_token, lease_until"
        )

        values[":error"] = error_message[:1000]

    table.update_item(
        Key=key,
        UpdateExpression=expression,
        ConditionExpression=(
            "processing_token = :token "
            "AND #s = :processing "
            "AND lease_until > :now"
        ),
        ExpressionAttributeNames={
            "#s": "status"
        },
        ExpressionAttributeValues=values
    )


# 5. Validate incoming invoice
def validate_invoice(message):

    company_id = message.get("company_id")
    invoice_id = message.get("invoice_id")
    currency = message.get("currency")

    amount = Decimal(
        str(message.get("amount", 0))
    )

    if not isinstance(company_id, str) or not company_id.strip():
        raise ValueError("Invalid company_id")

    if not isinstance(invoice_id, str) or not invoice_id.strip():
        raise ValueError("Invalid invoice_id")

    if not amount.is_finite() or amount <= 0:
        raise ValueError("Invalid invoice amount")

    if not isinstance(currency, str) or not currency.strip():
        raise ValueError("Missing currency")

    return {
        "company_id": company_id,
        "invoice_id": invoice_id,
        "amount": amount,
        "currency": currency
    }


# 6. Lambda handler
def lambda_handler(event, context):

    batch_item_failures = []

    for record in event["Records"]:

        message_id = record["messageId"]
        token = str(uuid.uuid4())

        try:

            message = json.loads(record["body"])
            invoice = validate_invoice(message)

            key = {
                "company_id": invoice["company_id"],
                "invoice_id": invoice["invoice_id"]
            }

            result = acquire_lock(invoice, token)

            log(
                "LOCK_RESULT",
                invoice_id=invoice["invoice_id"],
                result=result
            )

            if result in ("DUPLICATE", "TERMINAL"):
                continue

            if result not in ("ACQUIRED", "RECOVERED"):

                batch_item_failures.append({
                    "itemIdentifier": message_id
                })

                continue

            try:

                response = table.get_item(
                    Key=key,
                    ConsistentRead=True
                )

                attempts = int(response["Item"]["attempts"])

                process_invoice(invoice, attempts)

                update_status(
                    key,
                    token,
                    "PROCESSED"
                )

                log(
                    "INVOICE_PROCESSED",
                    invoice_id=invoice["invoice_id"]
                )

            except Exception as error:

                try:

                    update_status(
                        key,
                        token,
                        "RETRYABLE",
                        str(error)
                    )

                except Exception as update_error:

                    log(
                        "STATUS_UPDATE_FAILED",
                        error=str(update_error)
                    )

                raise

        except Exception as error:

            log(
                "INVOICE_PROCESSING_FAILED",
                message_id=message_id,
                error=str(error)
            )

            batch_item_failures.append({
                "itemIdentifier": message_id
            })

    return {
        "batchItemFailures": batch_item_failures
    }
