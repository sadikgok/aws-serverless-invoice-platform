
import argparse
import csv
import json
import time

from pathlib import Path

import boto3


REGION = "eu-north-1"
TABLE_NAME = "invoice-records-tf"


def chunks(items, size):

    for index in range(0, len(items), size):
        yield items[index:index + size]


def make_key(row, key_schema):

    key = {}

    for attribute in key_schema:

        name = attribute["AttributeName"]

        if name not in row:
            raise ValueError(
                f"Unsupported key attribute: {name}. "
                "Check the DynamoDB key schema."
            )

        key[name] = row[name]

    return key


def key_tuple(item, key_schema):

    return tuple(
        str(item[attribute["AttributeName"]])
        for attribute in key_schema
    )


def main():

    parser = argparse.ArgumentParser(
        description="Invoice Data Integrity Verification"
    )

    parser.add_argument("--csv", required=True)
    parser.add_argument("--profile", default=None)
    parser.add_argument("--status-field", default="status")
    parser.add_argument(
        "--expected-status",
        default="PROCESSED"
    )

    args = parser.parse_args()

    csv_path = Path(args.csv)

    with csv_path.open(
        encoding="utf-8",
        newline=""
    ) as csv_file:

        rows = list(csv.DictReader(csv_file))

    if not rows:
        raise ValueError("CSV report is empty")

    accepted = [
        row for row in rows
        if row["accepted"].lower() == "true"
    ]

    not_confirmed = [
        row["invoice_id"]
        for row in rows
        if row["accepted"].lower() != "true"
    ]

    aws_session = boto3.Session(
        profile_name=args.profile,
        region_name=REGION
    )

    dynamodb = aws_session.resource("dynamodb")

    table = dynamodb.Table(TABLE_NAME)

    key_schema = table.key_schema

    print(f"Table      : {TABLE_NAME}")
    print(f"Key schema : {key_schema}")
    print(f"CSV rows   : {len(rows)}")

    expected_keys = {}

    for row in rows:

        key = make_key(row, key_schema)

        identifier = key_tuple(key, key_schema)

        if identifier in expected_keys:
            raise ValueError(
                f"Duplicate key in CSV: {identifier}"
            )

        expected_keys[identifier] = key

    found_items = {}

    for batch in chunks(
        list(expected_keys.values()),
        100
    ):

        pending = {
            TABLE_NAME: {
                "Keys": batch,
                "ConsistentRead": True
            }
        }

        for attempt in range(8):

            response = dynamodb.batch_get_item(
                RequestItems=pending
            )

            for item in response.get(
                "Responses", {}
            ).get(TABLE_NAME, []):

                identifier = key_tuple(
                    item,
                    key_schema
                )

                found_items[identifier] = item

            pending = response.get(
                "UnprocessedKeys", {}
            )

            if not pending:
                break

            time.sleep(
                min(8, 0.25 * (2 ** attempt))
            )

        if pending:
            raise RuntimeError(
                "UnprocessedKeys remain after retries"
            )

    missing = []
    unexpected_status = []
    processed = 0

    for identifier in expected_keys:

        if identifier not in found_items:

            missing.append(identifier)
            continue

        item = found_items[identifier]

        status = item.get(args.status_field)

        if status == args.expected_status:
            processed += 1

        else:
            unexpected_status.append({
                "key": identifier,
                "status": status
            })

    success = (
        len(accepted) == len(rows)
        and processed == len(rows)
        and not missing
        and not unexpected_status
    )

    summary = {
        "table": TABLE_NAME,
        "submitted_invoices": len(rows),
        "api_confirmed_invoices": len(accepted),
        "api_unconfirmed_invoices": len(not_confirmed),
        "dynamodb_records_found": len(found_items),
        "processed_invoices": processed,
        "missing_invoices": len(missing),
        "unexpected_status_count": len(unexpected_status),
        "missing_keys": missing,
        "unexpected_status": unexpected_status,
        "api_unconfirmed_ids": not_confirmed,
        "verification_passed": success
    }

    output = csv_path.with_name(
        csv_path.stem + "-verification.json"
    )

    output.write_text(
        json.dumps(summary, indent=2, default=str),
        encoding="utf-8"
    )

    print("\nVERIFICATION SUMMARY")

    print(json.dumps(
        summary,
        indent=2,
        default=str
    ))

    print(f"\nReport: {output}")

    return 0 if success else 1


if __name__ == "__main__":
    raise SystemExit(main())
