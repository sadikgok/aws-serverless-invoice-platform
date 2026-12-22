"""Collect SQS CloudWatch metrics for the recorded load test windows.

Reads performance-analysis/sqs-test-windows.json and rewrites:
  sqs-raw-metrics.json, sqs-performance-comparison.csv,
  sqs-high-load-timeline.csv

CloudWatch keeps 1-minute datapoints for 15 days, so run this in time.
Existing files are only replaced when queue activity was actually found.
"""

import argparse
import csv
import json
import re

from datetime import datetime, timedelta, timezone
from pathlib import Path

import boto3


FOLDER = Path(__file__).resolve().parent / "performance-analysis"

# column name -> (metric, statistic)
MAIN_METRICS = {
    "PeakVisible": ("ApproximateNumberOfMessagesVisible", "Maximum"),
    "PeakInFlight": ("ApproximateNumberOfMessagesNotVisible", "Maximum"),
    "OldestAgeSec": ("ApproximateAgeOfOldestMessage", "Maximum"),
    "Sent": ("NumberOfMessagesSent", "Sum"),
    "Received": ("NumberOfMessagesReceived", "Sum"),
    "Deleted": ("NumberOfMessagesDeleted", "Sum"),
}
DLQ_METRIC = ("ApproximateNumberOfMessagesVisible", "Maximum")


def parse_date(value):
    """Convert PowerShell's /Date(ms)/ format to a UTC datetime."""
    milliseconds = int(re.search(r"\d+", value).group())
    return datetime.fromtimestamp(milliseconds / 1000, tz=timezone.utc)


def fetch(cloudwatch, queue, metric, statistic, start, end):
    response = cloudwatch.get_metric_statistics(
        Namespace="AWS/SQS",
        MetricName=metric,
        Dimensions=[{"Name": "QueueName", "Value": queue}],
        StartTime=start,
        EndTime=end,
        Period=60,
        Statistics=[statistic],
    )
    return {
        point["Timestamp"].astimezone(timezone.utc): point[statistic]
        for point in response["Datapoints"]
    }


def summarize(points, statistic):
    if not points:
        return ""
    values = points.values()
    return int(sum(values) if statistic == "Sum" else max(values))


def write_csv(path, rows):
    with path.open("w", encoding="utf-8", newline="") as file:
        writer = csv.DictWriter(file, fieldnames=list(rows[0]))
        writer.writeheader()
        writer.writerows(rows)


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--queue", default="invoice-processing-queue-tf")
    parser.add_argument("--dlq", default="invoice-processing-dlq-tf")
    parser.add_argument("--region", default="eu-north-1")
    parser.add_argument("--profile", default=None)
    args = parser.parse_args()

    cloudwatch = boto3.Session(
        profile_name=args.profile, region_name=args.region
    ).client("cloudwatch")

    windows = json.loads(
        (FOLDER / "sqs-test-windows.json").read_text(encoding="utf-8-sig")
    )

    raw, summary, timelines = [], [], {}

    for window in windows:
        start = parse_date(window["QueryStart"]).replace(
            second=0, microsecond=0
        )
        end = parse_date(window["QueryEnd"]) + timedelta(minutes=1)
        row = {"Invoices": window["Invoices"]}
        series = {}

        jobs = [
            (column, args.queue, metric, statistic)
            for column, (metric, statistic) in MAIN_METRICS.items()
        ] + [("PeakDlq", args.dlq, *DLQ_METRIC)]

        for column, queue, metric, statistic in jobs:
            points = fetch(cloudwatch, queue, metric, statistic, start, end)
            series[column] = points
            row[column] = summarize(points, statistic)
            raw.append({
                "RunId": window["RunId"],
                "Invoices": window["Invoices"],
                "Queue": queue,
                "Metric": metric,
                "Statistic": statistic,
                "PointCount": len(points),
                "Datapoints": [
                    {"TimestampUtc": time.isoformat(), "Value": points[time]}
                    for time in sorted(points)
                ],
            })

        summary.append(row)
        timelines[window["Invoices"]] = series
        print(row)

    if not any(row["Sent"] for row in summary):
        print("\nNo activity found. Files were NOT changed. "
              "Check --queue, --region and --profile.")
        return 1

    largest = timelines[max(timelines)]
    times = sorted({time for points in largest.values() for time in points})

    (FOLDER / "sqs-raw-metrics.json").write_text(
        json.dumps(raw, indent=2), encoding="utf-8"
    )
    write_csv(FOLDER / "sqs-performance-comparison.csv", summary)
    if times:
        write_csv(FOLDER / "sqs-high-load-timeline.csv", [
            {"TimestampUtc": time.isoformat(),
             **{column: points.get(time, "")
                for column, points in largest.items()}}
            for time in times
        ])

    print(f"\nFiles updated in {FOLDER}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
