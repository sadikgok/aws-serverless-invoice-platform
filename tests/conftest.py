import importlib.util
import json
import sys

from pathlib import Path

import boto3
import pytest

from moto import mock_aws


# Keep __pycache__ out of lambda/, which Terraform zips for deployment
sys.dont_write_bytecode = True

ROOT = Path(__file__).resolve().parent.parent
REGION = "eu-north-1"


def load_lambda(folder):
    path = ROOT / "lambda" / folder / "lambda_function.py"
    spec = importlib.util.spec_from_file_location(
        folder.replace("-", "_"), path
    )
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def create_table(dynamodb, name, sort_key):
    return dynamodb.create_table(
        TableName=name,
        BillingMode="PAY_PER_REQUEST",
        KeySchema=[
            {"AttributeName": "company_id", "KeyType": "HASH"},
            {"AttributeName": sort_key, "KeyType": "RANGE"},
        ],
        AttributeDefinitions=[
            {"AttributeName": "company_id", "AttributeType": "S"},
            {"AttributeName": sort_key, "AttributeType": "S"},
        ],
    )


class Platform:
    """Both Lambdas running against in-memory DynamoDB tables."""

    def __init__(self):
        dynamodb = boto3.resource("dynamodb", region_name=REGION)
        self.invoices = create_table(dynamodb, "invoices", "invoice_id")
        self.failures = create_table(dynamodb, "failures", "failure_id")
        self.processor = load_lambda("invoice-processor")
        self.failure_handler = load_lambda("invoice-failure-handler")

    @staticmethod
    def event(body, message_id="msg-1"):
        if not isinstance(body, str):
            body = json.dumps(body)
        return {"Records": [{"messageId": message_id, "body": body}]}

    def process(self, body, message_id="msg-1"):
        """Return True when the message was handled successfully."""
        result = self.processor.lambda_handler(
            self.event(body, message_id), None
        )
        return not result["batchItemFailures"]

    def handle_dlq(self, body, message_id="msg-1"):
        result = self.failure_handler.lambda_handler(
            self.event(body, message_id), None
        )
        return not result["batchItemFailures"]

    def invoice(self, invoice_id="INV-1"):
        return self.invoices.get_item(
            Key={"company_id": "COMP-1", "invoice_id": invoice_id}
        ).get("Item")


@pytest.fixture
def platform(monkeypatch):
    # Fake credentials, so a test can never reach a real AWS account
    monkeypatch.delenv("AWS_PROFILE", raising=False)
    monkeypatch.setenv("AWS_ACCESS_KEY_ID", "testing")
    monkeypatch.setenv("AWS_SECRET_ACCESS_KEY", "testing")
    monkeypatch.setenv("AWS_DEFAULT_REGION", REGION)
    monkeypatch.setenv("INVOICE_TABLE", "invoices")
    monkeypatch.setenv("FAILURE_TABLE", "failures")
    monkeypatch.delenv("SIMULATE_FAILURES", raising=False)

    with mock_aws():
        yield Platform()


@pytest.fixture
def invoice():
    return {
        "company_id": "COMP-1",
        "invoice_id": "INV-1",
        "amount": 150.5,
        "currency": "EUR",
    }
