
import argparse
import csv
import json
import math
import random
import threading
import time
import uuid

from collections import Counter
from concurrent.futures import ThreadPoolExecutor, as_completed
from datetime import datetime, timezone
from pathlib import Path
from urllib.parse import urlparse

import boto3
import requests

from botocore.auth import SigV4Auth
from botocore.awsrequest import AWSRequest
from requests.adapters import HTTPAdapter


REGION = "eu-north-1"
SERVICE = "execute-api"
COMPANY_ID = "COMPANY-LOADTEST"
RETRYABLE_STATUS = {429, 500, 502, 503, 504}

RESULTS_DIR = Path(__file__).resolve().parent / "results"
THREAD_LOCAL = threading.local()


def utc_now():
    return datetime.now(timezone.utc).isoformat()


class RateLimiter:

    def __init__(self, rate):
        self.interval = 1.0 / rate
        self.next_request = time.monotonic()
        self.lock = threading.Lock()

    def acquire(self):
        with self.lock:
            delay = self.next_request - time.monotonic()

            if delay > 0:
                time.sleep(delay)

            self.next_request = time.monotonic() + self.interval


def get_http_session():

    if not hasattr(THREAD_LOCAL, "session"):
        session = requests.Session()

        adapter = HTTPAdapter(max_retries=0)

        session.mount("https://", adapter)

        THREAD_LOCAL.session = session

    return THREAD_LOCAL.session


def sign_request(url, body, credentials):

    request = AWSRequest(
        method="POST",
        url=url,
        data=body,
        headers={
            "Content-Type": "application/json"
        }
    )

    SigV4Auth(
        credentials.get_frozen_credentials(),
        SERVICE,
        REGION
    ).add_auth(request)

    return dict(request.headers.items())


def send_invoice(
    index,
    run_id,
    url,
    credentials,
    limiter,
    max_retries
):

    invoice_id = f"INV-LT-{run_id}-{index:05d}"

    payload = {
        "company_id": COMPANY_ID,
        "invoice_id": invoice_id,
        "amount": 15000.50,
        "currency": "TRY"
    }

    body = json.dumps(payload).encode("utf-8")

    result = {
        "run_id": run_id,
        "company_id": COMPANY_ID,
        "invoice_id": invoice_id,
        "accepted": False,
        "status_code": 0,
        "attempts": 0,
        "latency_ms": 0,
        "total_elapsed_ms": 0,
        "attempt_statuses": "",
        "error": ""
    }

    started = time.perf_counter()
    attempt_statuses = []

    for attempt in range(max_retries + 1):

        limiter.acquire()

        result["attempts"] = attempt + 1
        result["status_code"] = 0

        headers = sign_request(
            url,
            body,
            credentials
        )

        request_started = time.perf_counter()

        try:
            response = get_http_session().post(
                url,
                data=body,
                headers=headers,
                timeout=(5, 15),
                allow_redirects=False
            )

            result["latency_ms"] = round(
                (time.perf_counter() - request_started) * 1000,
                2
            )

            result["status_code"] = response.status_code

            attempt_statuses.append(
                str(response.status_code)
            )

            if 200 <= response.status_code < 300:

                result["accepted"] = True
                result["error"] = ""
                break

            result["error"] = response.text[:300]

            if response.status_code not in RETRYABLE_STATUS:
                break

        except (
            requests.exceptions.Timeout,
            requests.exceptions.ConnectionError
        ) as exc:

            result["latency_ms"] = round(
                (time.perf_counter() - request_started) * 1000,
                2
            )

            result["error"] = str(exc)[:300]
            attempt_statuses.append("NETWORK_ERROR")

        except requests.exceptions.RequestException as exc:

            result["error"] = str(exc)[:300]
            attempt_statuses.append("REQUEST_ERROR")
            break

        if attempt < max_retries:

            delay = min(8, 0.5 * (2 ** attempt))
            jitter = random.uniform(0, 0.25)

            time.sleep(delay + jitter)

    result["total_elapsed_ms"] = round(
        (time.perf_counter() - started) * 1000,
        2
    )

    result["attempt_statuses"] = "|".join(
        attempt_statuses
    )

    return result


def percentile(values, percent):

    if not values:
        return None

    ordered = sorted(values)

    index = max(
        0,
        math.ceil(len(ordered) * percent / 100) - 1
    )

    return round(ordered[index], 2)


def main():

    parser = argparse.ArgumentParser(
        description="AWS Serverless Invoice Load Test"
    )

    parser.add_argument("--url", required=True)
    parser.add_argument("--count", type=int, default=10)
    parser.add_argument("--rate", type=float, default=5)
    parser.add_argument("--workers", type=int, default=5)
    parser.add_argument("--max-retries", type=int, default=3)
    parser.add_argument("--profile", default=None)
    parser.add_argument("--dry-run", action="store_true")

    args = parser.parse_args()

    if not 1 <= args.count <= 10000:
        parser.error("count must be between 1 and 10000")

    if not 0 < args.rate <= 100:
        parser.error("rate must be between 0 and 100")

    if not 1 <= args.workers <= 100:
        parser.error("workers must be between 1 and 100")

    if not 0 <= args.max_retries <= 5:
        parser.error("max-retries must be between 0 and 5")

    parsed_url = urlparse(args.url)

    if (
        parsed_url.scheme != "https"
        or not parsed_url.hostname
        or not parsed_url.hostname.endswith(
            f".execute-api.{REGION}.amazonaws.com"
        )
        or not parsed_url.path.endswith("/invoices")
        or parsed_url.username
        or parsed_url.password
        or parsed_url.query
        or parsed_url.fragment
    ):
        parser.error("Invalid invoice API endpoint")

    run_id = (
        datetime.now(timezone.utc).strftime("%Y%m%d%H%M%S")
        + "-"
        + uuid.uuid4().hex[:8]
    )

    aws_session = boto3.Session(
        profile_name=args.profile,
        region_name=REGION
    )

    credentials = aws_session.get_credentials()

    if credentials is None:
        raise RuntimeError("AWS credentials not found")

    print("=" * 60)
    print("AWS SERVERLESS INVOICE LOAD TEST")
    print("=" * 60)
    print(f"Run ID       : {run_id}")
    print(f"Region       : {REGION}")
    print(f"Endpoint     : {args.url}")
    print(f"Invoices     : {args.count}")
    print(f"Target RPS   : {args.rate}")
    print(f"Workers      : {args.workers}")
    print(f"Max retries  : {args.max_retries}")
    print(f"Dry run      : {args.dry_run}")

    if args.dry_run:

        print("\nSample payload:")

        print(json.dumps({
            "company_id": COMPANY_ID,
            "invoice_id": f"INV-LT-{run_id}-00001",
            "amount": 15000.50,
            "currency": "TRY"
        }, indent=2))

        print("\nDRY RUN COMPLETE")
        print("No invoice requests were sent.")

        return 0

    RESULTS_DIR.mkdir(parents=True, exist_ok=True)

    limiter = RateLimiter(args.rate)

    results = []

    started_at = utc_now()
    started = time.perf_counter()

    csv_path = RESULTS_DIR / f"{run_id}-results.csv"

    with csv_path.open(
        "w",
        newline="",
        encoding="utf-8"
    ) as csv_file:

        writer = None

        with ThreadPoolExecutor(
            max_workers=args.workers
        ) as executor:

            futures = [
                executor.submit(
                    send_invoice,
                    index,
                    run_id,
                    args.url,
                    credentials,
                    limiter,
                    args.max_retries
                )
                for index in range(1, args.count + 1)
            ]

            for completed, future in enumerate(
                as_completed(futures),
                start=1
            ):

                result = future.result()
                results.append(result)

                if writer is None:
                    writer = csv.DictWriter(
                        csv_file,
                        fieldnames=list(result.keys())
                    )
                    writer.writeheader()

                writer.writerow(result)
                csv_file.flush()

                if (
                    completed % 100 == 0
                    or completed == args.count
                ):
                    print(
                        f"Completed: "
                        f"{completed}/{args.count}"
                    )

    elapsed = time.perf_counter() - started

    accepted = [
        row for row in results
        if row["accepted"]
    ]

    latencies = [
        row["latency_ms"]
        for row in accepted
    ]

    total_attempts = sum(
        row["attempts"] for row in results
    )

    attempt_status_counts = Counter()

    for row in results:
        attempt_status_counts.update(
            row["attempt_statuses"].split("|")
        )

    summary = {
        "run_id": run_id,
        "region": REGION,
        "started_at_utc": started_at,
        "finished_at_utc": utc_now(),
        "requested_invoices": args.count,
        "accepted_invoices": len(accepted),
        "failed_invoices": args.count - len(accepted),
        "target_rps": args.rate,
        "workers": args.workers,
        "total_http_attempts": total_attempts,
        "retry_attempts": total_attempts - args.count,
        "elapsed_seconds": round(elapsed, 2),
        "actual_attempt_rps": round(
            total_attempts / elapsed, 2
        ),
        "accepted_per_second": round(
            len(accepted) / elapsed, 2
        ),
        "success_rate_percent": round(
            len(accepted) / args.count * 100, 2
        ),
        "latency_ms": {
            "min": min(latencies) if latencies else None,
            "avg": round(
                sum(latencies) / len(latencies), 2
            ) if latencies else None,
            "p50": percentile(latencies, 50),
            "p95": percentile(latencies, 95),
            "p99": percentile(latencies, 99),
            "max": max(latencies) if latencies else None
        },
        "final_status_counts": dict(
            Counter(
                str(row["status_code"])
                for row in results
            )
        ),
        "all_attempt_status_counts": dict(
            attempt_status_counts
        ),
        "csv_report": csv_path.name
    }

    summary_path = (
        RESULTS_DIR / f"{run_id}-summary.json"
    )

    summary_path.write_text(
        json.dumps(summary, indent=2),
        encoding="utf-8"
    )

    print("\nLOAD TEST SUMMARY")
    print(json.dumps(summary, indent=2))

    print(f"\nCSV report  : {csv_path}")
    print(f"JSON report : {summary_path}")

    return 0 if len(accepted) == args.count else 1


if __name__ == "__main__":
    raise SystemExit(main())
