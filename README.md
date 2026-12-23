# AWS Serverless Invoice Processing Platform

[![CI](https://github.com/sadikgok/aws-serverless-invoice-platform/actions/workflows/ci.yml/badge.svg)](https://github.com/sadikgok/aws-serverless-invoice-platform/actions/workflows/ci.yml)
![AWS](https://img.shields.io/badge/AWS-Cloud-FF9900?logo=amazonwebservices)
![Terraform](https://img.shields.io/badge/Terraform-IaC-844FBA?logo=terraform)
![Python](https://img.shields.io/badge/Python-Lambda-3776AB?logo=python)
![Architecture](https://img.shields.io/badge/Architecture-Serverless-success)
![Region](https://img.shields.io/badge/Region-eu--north--1-blue)
![Load Test](https://img.shields.io/badge/Load%20Test-10%2C000%20Invoices-success)

A resilient, event-driven, and cost-efficient invoice processing platform built on AWS using serverless architecture and Terraform Infrastructure as Code.

The project demonstrates practical Cloud Engineering and DevOps capabilities, including asynchronous processing, fault tolerance, infrastructure automation, security, observability, performance testing, and cloud cost optimization.

---

## 1. Executive Summary

Financial applications often experience unpredictable traffic patterns, particularly during month-end accounting operations, billing cycles, and financial reporting periods.

Traditional synchronous processing architectures may struggle with sudden traffic spikes, duplicate requests, temporary service failures, and infrastructure costs.

This project addresses these challenges through a decoupled serverless architecture that separates invoice ingestion from invoice processing.

### Key Results

| Metric | Result |
|---|---:|
| Total API requests tested | 11,110 |
| Largest individual load test | 10,000 invoices |
| API acceptance success rate | 100% |
| Failed API requests | 0 |
| Client-side retry attempts | 0 |
| High-load invoices verified as `PROCESSED` in DynamoDB | 10,000 of 10,000 |
| High-load peak queue backlog | 7,507 messages |
| High-load processing rate at concurrency 2 | about 12 invoices/s |
| High-load achieved request rate | 48.77 RPS |
| High-load average API latency | 99.94 ms |
| High-load p95 API latency | 110.69 ms |
| High-load p99 API latency | 248.10 ms |
| Estimated variable cost per 10,000 invoices | $0.0428 |
| Infrastructure provisioning | Terraform |
| AWS Region | eu-north-1 (Stockholm) |

API latency covers ingestion only. Downstream completion of the 10,000-invoice test was verified separately against DynamoDB and SQS metrics (see section 12).

---

## 2. Business Problem

The platform was designed around a realistic financial processing scenario in which multiple organizations submit invoices through a centralized API.

The architecture addresses the following challenges:

- Unpredictable invoice submission volumes.
- Sudden traffic spikes during accounting periods.
- Duplicate invoice submissions.
- Concurrent processing of the same invoice.
- Temporary processing failures.
- Permanently invalid or unprocessable messages.
- Limited operational visibility.
- Unnecessary infrastructure expenditure during idle periods.
- Manual and inconsistent infrastructure deployment.

### Project Objectives

- Accept invoice requests asynchronously.
- Decouple API ingestion from processing capacity.
- Protect invoice records against duplicate processing.
- Implement controlled retries and failure isolation.
- Provide operational monitoring and alerting.
- Provision infrastructure using reusable Terraform modules.
- Evaluate API performance under controlled load.
- Estimate operating costs across different workload volumes.

---

## 3. AWS Architecture

```mermaid
flowchart TD
    Client["Authorized API Client"]

    subgraph AWS["AWS Cloud — eu-north-1"]
        API["Amazon API Gateway<br/>HTTP API · IAM Authorization"]
        Role["IAM Integration Role"]
        SQS["Amazon SQS<br/>invoice-processing"]
        Lambda["AWS Lambda<br/>invoice-processor"]
        Records[("DynamoDB<br/>invoice-records<br/>Invoices · Locks · Status")]
        DLQ["Amazon SQS<br/>invoice-processing-dlq"]
        Failure["AWS Lambda<br/>failure-handler"]
        Archive[("DynamoDB<br/>invoice-failures")]
        CW["Amazon CloudWatch<br/>Logs · Metrics · Dashboard · Alarms"]
        SNS["Amazon SNS"]
        TF["Terraform"]
        S3[("Amazon S3<br/>Remote Terraform State")]

        API -->|"Direct AWS Integration"| SQS
        Role -.->|"SendMessage Permission"| SQS
        API -.-> Role

        SQS -->|"Event Source Mapping"| Lambda
        Lambda -->|"Conditional Lock and Persist"| Records

        SQS -->|"Redrive Policy"| DLQ
        DLQ --> Failure
        Failure -->|"Archive Failure"| Archive
        Failure -->|"Mark as FAILED"| Records

        API -.-> CW
        SQS -.-> CW
        DLQ -.-> CW
        Lambda -.-> CW
        Failure -.-> CW
        CW -->|"Alarm Notifications"| SNS

        TF --> S3
        TF -.->|"Provision and Manage"| API
        TF -.-> SQS
        TF -.-> Lambda
        TF -.-> Records
    end

    Client -->|"HTTPS · AWS SigV4"| API
    SNS --> Email["Operations Email"]

    classDef api fill:#8C4FFF,color:#fff,stroke:#6938C0
    classDef queue fill:#E7157B,color:#fff,stroke:#A81059
    classDef compute fill:#ED7100,color:#fff,stroke:#B45600
    classDef database fill:#3B48CC,color:#fff,stroke:#28359C
    classDef security fill:#DD344C,color:#fff,stroke:#AA2337
    classDef storage fill:#3F8624,color:#fff,stroke:#2B6018
    classDef monitoring fill:#C925D1,color:#fff,stroke:#961A9D
    classDef terraform fill:#844FBA,color:#fff,stroke:#603589

    class API api
    class SQS,DLQ queue
    class Lambda,Failure compute
    class Records,Archive database
    class Role security
    class S3 storage
    class CW,SNS monitoring
    class TF terraform
```

---

## 4. Technology Stack

| Technology | Purpose |
|---|---|
| Amazon API Gateway | Secure HTTP API and request ingestion |
| Amazon SQS | Asynchronous message buffering |
| Amazon SQS DLQ | Isolation of repeatedly failed messages |
| AWS Lambda | Serverless invoice processing and failure handling |
| Amazon DynamoDB | Invoice persistence, idempotency, locking, and failure management |
| AWS IAM | Authentication and least-privilege authorization |
| Amazon CloudWatch | Logs, metrics, dashboards, and alarms |
| Amazon SNS | Operational email notifications |
| Amazon S3 | Terraform remote state storage |
| Terraform | Infrastructure as Code |
| Python | Invoice processing and load testing |
| AWS CLI | Infrastructure validation and operational testing |
| Git and GitHub | Version control and project documentation |
| GitHub Actions | Automated unit tests and Terraform checks |

---

## 5. Invoice Processing Workflow

### 5.1 Request Ingestion

An authorized client submits an invoice through Amazon API Gateway.

The HTTP API uses AWS IAM authorization and AWS Signature Version 4 authentication.

API Gateway integrates directly with Amazon SQS without requiring an intermediate Lambda function.

Once the message is accepted by SQS, the API can return a response independently of downstream processing.

### 5.2 Asynchronous Message Buffering

Amazon SQS Standard Queue acts as a durable buffer between the API and the processing layer.

This decoupling allows the ingestion layer to accept requests even when downstream processing capacity is temporarily constrained.

SQS Standard provides at-least-once delivery. Therefore, the application is designed to tolerate duplicate message delivery.

### 5.3 Lambda Batch Processing

AWS Lambda consumes messages through an SQS Event Source Mapping.

Messages are processed in batches of up to five records.

Maximum concurrency is configured to limit simultaneous processing and control downstream resource consumption.

### 5.4 Idempotency and Distributed Locking

DynamoDB conditional operations are used to coordinate invoice processing.

The lock is stored on the invoice item itself in the `invoice-records` table, as a processing token with a 60-second lease. No separate lock table is needed.

The implemented mechanisms address:

- Duplicate invoice detection.
- Concurrent processing attempts.
- Active processing locks.
- Expired lock recovery.
- Retryable processing failures.

These mechanisms are designed to prevent duplicate business effects in an at-least-once delivery environment.

The platform does not rely on an exactly-once delivery guarantee from SQS.

### 5.5 Invoice Persistence

Successfully processed invoice records are stored in DynamoDB.

DynamoDB On-Demand capacity mode allows the platform to accommodate variable workloads without manually provisioning read and write capacity.

### 5.6 Failure Handling

Messages that cannot be successfully processed are retried according to the SQS visibility timeout and redrive policy.

Repeatedly unsuccessful messages are transferred to a Dead Letter Queue.

A dedicated failure-handler Lambda processes DLQ messages and stores failure information in DynamoDB for operational visibility and investigation.

---

## 6. Infrastructure Configuration

| Component | Configuration |
|---|---|
| AWS Region | eu-north-1 |
| API Type | HTTP API |
| API Authorization | AWS IAM |
| API Gateway Rate Limit | 100 RPS |
| API Gateway Burst Limit | 200 |
| SQS Queue Type | Standard |
| SQS Visibility Timeout | 180 seconds |
| SQS Max Receive Count | 3 |
| Lambda Batch Size | 5 |
| Lambda Maximum Concurrency | 2 |
| Lambda Memory | 128 MB |
| Partial Batch Response | Enabled |
| DynamoDB Capacity Mode | PAY_PER_REQUEST |
| Terraform State | S3 Remote Backend |
| Terraform State Locking | Enabled |

The configuration represents a controlled portfolio environment rather than an unrestricted production deployment.

---

## 7. Architectural Decisions and Trade-offs

### 7.1 Direct API Gateway to SQS Integration

**Decision:** Integrate API Gateway directly with Amazon SQS.

**Alternative:** API Gateway → Lambda → SQS.

**Rationale:**

- Eliminates an unnecessary compute layer.
- Reduces Lambda invocation costs.
- Reduces operational complexity.
- Removes an additional application-level failure point.
- Separates ingestion from processing.

**Trade-off:** Complex synchronous business validation is not performed by an intermediate ingestion Lambda.

### 7.2 SQS Standard Instead of FIFO

**Decision:** Use an SQS Standard Queue.

**Rationale:**

- Supports scalable asynchronous workloads.
- Does not require strict global invoice ordering.
- Provides a flexible message-buffering architecture.

**Trade-off:** Duplicate delivery and out-of-order delivery must be tolerated by the application.

### 7.3 DynamoDB On-Demand Capacity

**Decision:** Use PAY_PER_REQUEST capacity mode.

**Rationale:**

- Suitable for unpredictable invoice volumes.
- Avoids paying for unused provisioned throughput.
- Reduces capacity management overhead.

**Trade-off:** Predictable, consistently high-volume workloads may benefit from a separate provisioned-capacity cost evaluation.

### 7.4 Partial Batch Response

**Decision:** Enable partial batch failure reporting.

**Rationale:**

- Successfully processed messages do not need to be retried when another message in the batch fails.
- Reduces unnecessary Lambda execution.
- Reduces duplicate processing attempts.
- Improves failure isolation.

### 7.5 Controlled Lambda Concurrency

**Decision:** Configure maximum concurrency to two.

**Rationale:**

- Limits simultaneous processing.
- Controls downstream resource consumption.
- Demonstrates workload backpressure.
- Allows SQS to absorb temporary traffic spikes.

**Trade-off:** A sustained ingestion rate above the processing rate can increase queue depth and message age.

### 7.6 Idempotency and Distributed Locking

**Decision:** Use DynamoDB-backed idempotency and locking mechanisms.

**Rationale:**

- Protects financial data integrity.
- Coordinates concurrent processing attempts.
- Supports recovery from expired locks.
- Reduces duplicate business operations.

**Trade-off:** Additional DynamoDB operations increase request costs and application complexity.

For financial workloads, data integrity is prioritized over minimizing every individual database operation.

---

## 8. Security Architecture

Security is implemented through AWS-native authentication and authorization mechanisms.

### IAM Authorization

API Gateway requires authorized requests signed using AWS Signature Version 4.

Anonymous clients cannot invoke the protected API without appropriate authorization.

### Least-Privilege IAM

Dedicated IAM permissions are used for:

- API Gateway to SQS integration.
- Lambda consumption of SQS messages.
- Lambda access to required DynamoDB tables.
- CloudWatch logging.
- Failure processing.

Permissions are scoped according to the responsibilities of each component.

### Reduced Infrastructure Exposure

The architecture does not require:

- Public EC2 application servers.
- SSH access.
- Bastion hosts.
- Public database endpoints.
- Internet-facing application load balancers.

### Infrastructure State Security

Terraform uses a remote S3 backend with state locking.

Terraform state files, credentials, and sensitive configuration values must not be committed to GitHub.

---

## 9. Reliability and Fault Tolerance

| Mechanism | Purpose |
|---|---|
| SQS Message Buffering | Absorb temporary traffic spikes |
| Visibility Timeout | Temporarily hide messages during processing |
| Retry Mechanism | Recover from temporary failures |
| Dead Letter Queue | Isolate repeatedly unsuccessful messages |
| Partial Batch Response | Retry only failed batch records |
| Idempotency | Prevent duplicate business effects |
| Distributed Locking | Coordinate concurrent processing attempts |
| Expired Lock Recovery | Recover from abandoned processing locks |
| Timed-out Invoice Handling | Mark invoices as `FAILED` when every attempt timed out while holding the lock |
| Failure Handler | Persist failure information for investigation |
| Maximum Concurrency | Protect downstream processing resources |

### Failure Simulation

Two test invoice IDs trigger controlled failures: `INV-10003` fails once and then succeeds, and `INV-10004` always fails and reaches the DLQ. The simulation is disabled by default and is enabled only for testing:

```bash
terraform apply -var="simulate_failures=true"
```

### Permanent Failure Test

A malformed message was sent to the deployed queue on 22 December 2026 to verify the full failure path. Three alarms reported it by email:

| Time (UTC) | Alarm | Meaning |
|---|---|---|
| 16:42:04 | `invoice-processing-failures-tf` | First processing attempt failed |
| 16:50:41 | `invoice-queue-age-tf` | Message has been in the queue for more than 300 seconds |
| 16:51:02 | `invoice-archived-failures-tf` | Retries exhausted, message archived from the DLQ |

![Archived failure alarm details from the SNS email](docs/images/archived-failure-alarm.png)

### Automated Tests

Unit tests run both Lambda functions against in-memory DynamoDB tables, without an AWS account:

```bash
pip install -r tests/requirements.txt
python -m pytest tests
```

GitHub Actions runs these tests on every push and pull request, together with `terraform fmt` and `terraform validate`. The pipeline has no AWS credentials and does not deploy.

### Validated Failure Scenarios

The following scenarios were exercised during project development:

- Basic SQS message submission and retrieval.
- Message visibility timeout behavior.
- SQS redrive policy and DLQ routing.
- Lambda and SQS integration.
- Retryable processing failures.
- Permanent processing failures.
- Partial batch failure handling.
- Duplicate invoice detection.
- Active distributed lock handling.
- Expired lock recovery.
- DLQ consumer processing.
- DynamoDB persistence.
- IAM permission troubleshooting.

---

## 10. Monitoring and Observability

Amazon CloudWatch provides operational visibility across the serverless processing platform.

### Monitoring Components

- CloudWatch Logs.
- CloudWatch service metrics.
- Custom metrics and metric filters.
- CloudWatch Logs Insights.
- CloudWatch Dashboard.
- CloudWatch Alarms.
- SNS email notifications.

### Key Operational Metrics

| Service | Metric | Operational Purpose |
|---|---|---|
| API Gateway | Count | Request volume |
| API Gateway | Latency | API response performance |
| API Gateway | 4XX | Client and authorization errors |
| API Gateway | 5XX | Server-side failures |
| SQS | ApproximateNumberOfMessagesVisible | Queue backlog |
| SQS | ApproximateAgeOfOldestMessage | Processing delay |
| SQS | NumberOfMessagesDeleted | Message consumption activity |
| DLQ | ApproximateNumberOfMessagesVisible | Detects a failure handler that is not draining the DLQ |
| Custom | InvoiceArchivedFailures | Permanently failed invoices archived from the DLQ |
| Lambda | Invocations | Processing activity |
| Lambda | Errors | Function-level failures |
| Lambda | Duration | Execution performance |
| Lambda | ConcurrentExecutions | Concurrent processing activity |
| Lambda | Throttles | Concurrency-related limitations |
| DynamoDB | ThrottledRequests | Database capacity issues |

The dashboard during the 10,000-invoice test (times in UTC+3):

![CloudWatch dashboard during the high load test](docs/images/cloudwatch-dashboard.png)

CloudWatch alarms and SNS notifications provide a mechanism for detecting operational problems without continuously inspecting individual AWS services.

---

## 11. Infrastructure as Code

All core application infrastructure is managed using Terraform.

The infrastructure was organized into reusable modules covering:

- SQS and Dead Letter Queue.
- DynamoDB.
- IAM and security.
- Lambda functions and Event Source Mapping.
- API Gateway.
- CloudWatch and SNS.

### Infrastructure Management Benefits

- Repeatable deployments.
- Version-controlled infrastructure definitions.
- Reduced manual configuration errors.
- Modular infrastructure management.
- Consistent resource configuration.
- Infrastructure change visibility through Terraform plans.

### Remote State Management

Terraform state is stored remotely in Amazon S3.

State locking protects against conflicting concurrent Terraform operations.

The remote backend separates infrastructure state from the local development environment.

---

## 12. Load Testing and Performance Analysis

A Python-based load testing utility was used to submit authorized invoice requests to the deployed API.

The platform was evaluated using progressively larger workloads.

### Test Scenarios

| Test | Invoice Requests |
|---|---:|
| Smoke Test | 10 |
| Controlled Load Test | 100 |
| Medium Load Test | 1,000 |
| High Load Test | 10,000 |
| Total | 11,110 |

### Aggregated API Results

| Metric | Measured Result |
|---|---:|
| Total Requests | 11,110 |
| Successful API Requests | 11,110 |
| Failed API Requests | 0 |
| Client-side Retry Attempts | 0 |
| API Acceptance Success Rate | 100% |

### High Load Test Results

| Metric | Measured Result |
|---|---:|
| Invoice Requests | 10,000 |
| Actual Attempt Rate | 48.77 RPS |
| Average API Latency | 99.94 ms |
| p95 API Latency | 110.69 ms |
| p99 API Latency | 248.10 ms |

The final part of the test run, shown at six times the original speed:

![Load test finishing 10,000 invoice requests](docs/images/load-test.gif)

### End-to-End Processing Results

After the high load test, every submitted invoice was looked up in DynamoDB with `load-tests/verify_results.py`. SQS metrics were collected from CloudWatch with `load-tests/collect_sqs_metrics.py`.

| Metric | Measured Result |
|---|---:|
| Invoices submitted | 10,000 |
| Invoices with status `PROCESSED` | 10,000 |
| Missing invoices | 0 |
| SQS messages sent / received / deleted | 10,000 / 10,000 / 10,000 |
| Peak queue backlog | 7,507 messages |
| Peak messages in flight | 10 |
| Peak age of oldest message | 592 seconds |
| Processing rate while draining the backlog | about 733 per minute (12 per second) |
| Peak DLQ messages | 0 |
| Lambda invocations | 2,003 |
| Average / maximum Lambda duration | 490 ms / 802 ms |
| Average API Gateway latency, server side | about 7 to 9 ms |

![Queue behaviour during the 10,000-invoice test](docs/images/high-load-queue.png)

The API accepted all invoices in about 3.5 minutes, while processing took about 14 minutes. The peak of 10 messages in flight equals two batches of five, in line with the event source limit of two. CloudWatch reported a maximum of three concurrent Lambda executions, one above that setting.

The API latency in the previous table was measured on the client and includes the network path from the test machine. API Gateway itself added less than 10 ms on average.

The queue age alarm (300-second threshold) entered the ALARM state at 21:07:59 UTC and sent an SNS email, which confirms that the alerting path works under real load.

![Queue age alarm details from the SNS email](docs/images/queue-age-alarm.png)

### Performance Interpretation

The results demonstrate that the API ingestion layer successfully accepted all requests during the tested workloads without client-side retries.

The high-load test achieved approximately 49 requests per second.

The asynchronous architecture allows the API to acknowledge accepted messages independently of downstream invoice processing.

### Performance Limitations

- Business processing is simulated: the processor validates, locks, and records invoices but does not call a real ERP system. A real integration would lower the processing rate.
- End-to-end completion was verified for the 10,000-invoice test.
- API latency does not represent end-to-end processing latency.
- The test does not establish maximum platform throughput.
- At concurrency 2, sustained traffic above about 12 invoices per second would grow the queue. Higher volumes require a higher concurrency limit.
- Monthly workload projections are cost scenarios, not validated production capacity benchmarks.

---

## 13. Cost Analysis

The platform uses a consumption-based serverless architecture.

There are no continuously running EC2 application servers, NAT Gateways, application load balancers, RDS instances, or Kubernetes clusters in the application architecture.

### Cost Model Assumptions

- Lambda memory: 128 MB.
- Average Lambda batch occupancy: five messages.
- Average Lambda duration: 490 ms per invocation, measured during the 10,000-invoice test (2,003 invocations).
- DynamoDB consumption: two WRUs and one RRU per invoice, measured during the 10,000-invoice test.
- Log ingestion: approximately 2 KB per invoice.
- Persistent storage: approximately 1 KB per invoice.
- Illustrative fixed monitoring cost: $4.10 per month.
- Free Tier benefits and promotional credits excluded.

Lambda duration, batch occupancy, and DynamoDB consumption are based on measured values. The remaining unit prices and resource consumption values are modeling assumptions rather than verified billing measurements.

### Estimated Monthly Service Costs

| AWS Service | 100K Invoices | 1M Invoices | 10M Invoices |
|---|---:|---:|---:|
| API Gateway | $0.10 | $1.00 | $10.00 |
| SQS | $0.06 | $0.56 | $5.60 |
| Lambda | $0.02 | $0.24 | $2.44 |
| DynamoDB Requests | $0.15 | $1.48 | $14.75 |
| CloudWatch Logs | $0.10 | $1.00 | $10.00 |
| Variable Processing Cost | $0.43 | $4.28 | $42.79 |
| Monitoring | $4.10 | $4.10 | $4.10 |
| DynamoDB Storage | $0.03 | $0.27 | $2.69 |
| **Estimated Monthly Total** | **$4.55** | **$8.65** | **$49.58** |

Totals are calculated using unrounded values.

### Estimated Load Test Cost

| Workload | Estimated Variable Cost |
|---|---:|
| 10 invoices | $0.000043 |
| 100 invoices | $0.000428 |
| 1,000 invoices | $0.004279 |
| 10,000 invoices | $0.042787 |
| Total: 11,110 invoices | $0.047537 |

### Cost Optimization Strategies

- Direct API Gateway to SQS integration.
- Lambda batch processing.
- Partial batch failure reporting.
- DynamoDB On-Demand capacity.
- Idempotent invoice processing.
- Controlled Lambda concurrency.
- API Gateway throttling.
- Dead Letter Queue failure isolation.
- Elimination of continuously running application servers.

### Cost Model Limitations

The estimates exclude additional operational expenses such as empty SQS polling, SNS notifications, accumulated historical storage, log retention, Logs Insights queries, Terraform state storage, data transfer, taxes, and additional failure-processing activity.

Actual costs depend on AWS regional pricing, workload characteristics, item sizes, execution duration, retry frequency, and retention policies.

These estimates are not actual AWS billing results.

### Pricing References

- [AWS Pricing Calculator](https://calculator.aws/)
- [Amazon API Gateway Pricing](https://aws.amazon.com/api-gateway/pricing/)
- [Amazon SQS Pricing](https://aws.amazon.com/sqs/pricing/)
- [AWS Lambda Pricing](https://aws.amazon.com/lambda/pricing/)
- [Amazon DynamoDB Pricing](https://aws.amazon.com/dynamodb/pricing/)
- [Amazon CloudWatch Pricing](https://aws.amazon.com/cloudwatch/pricing/)

---

## 14. Scalability

The architecture separates API ingestion capacity from processing capacity.

API Gateway handles incoming requests, while SQS buffers messages until Lambda processing capacity becomes available.

This design allows independent management of:

- API request throughput.
- Queue backlog.
- Lambda processing concurrency.
- Database request consumption.
- Operational costs.

The current concurrency limit is intentionally conservative.

Higher sustained production workloads would require capacity evaluation based on queue age, processing duration, downstream limits, and business latency requirements.

The platform demonstrates scalable architectural principles without claiming unlimited throughput.

---

## 15. Deployment Guide

### Prerequisites

- AWS account.
- AWS CLI.
- Terraform 1.10 or later.
- Python 3.
- Git.
- Valid AWS credentials with appropriate permissions.

### Step 1 — Clone the Repository

```bash
git clone https://github.com/sadikgok/aws-serverless-invoice-platform.git
cd aws-serverless-invoice-platform
```

### Step 2 — Configure AWS Authentication

Configure an authorized AWS CLI profile or use an existing authenticated session.

Verify the active identity:

```bash
aws sts get-caller-identity
```

Verify the intended deployment region:

```bash
aws configure get region
```

The project targets `eu-north-1`.

### Step 3 — Create the State Bucket and Settings

The `bootstrap` configuration creates the S3 bucket that stores the Terraform state. Run it once per AWS account:

```bash
cd terraform/bootstrap
terraform init
terraform apply
cd ..
```

Create your local settings from the example files:

```bash
cp backend.hcl.example backend.hcl
cp terraform.tfvars.example terraform.tfvars
```

- In `backend.hcl`, set the bucket name printed by the bootstrap output `state_bucket_name`.
- In `terraform.tfvars`, set the email address that receives the alarms.

Both files are ignored by Git.

### Step 4 — Initialize Terraform

Run the remaining commands in the `terraform` directory:

```bash
terraform init "-backend-config=backend.hcl"
```

### Step 5 — Validate Infrastructure

```bash
terraform validate
```

### Step 6 — Review the Execution Plan

```bash
terraform plan
```

Review all proposed infrastructure changes before applying them.

### Step 7 — Deploy Infrastructure

```bash
terraform apply
```

### Step 8 — Review Terraform Outputs

```bash
terraform output
```

### Step 9 — Verify Deployment

Verify the following resources:

- API Gateway HTTP API.
- SQS processing queue and DLQ.
- Lambda functions.
- SQS Event Source Mapping.
- DynamoDB tables.
- IAM roles and policies.
- CloudWatch dashboard and alarms.
- SNS subscription.

Confirm the SNS email subscription when required.

---

## 16. Load Testing

The existing load testing utility is located in the `load-tests` directory.

The following commands document the usage of the existing utility. They are not required to be rerun for project completion.

```powershell
cd load-tests

$ApiUrl = "https://YOUR-API-ID.execute-api.eu-north-1.amazonaws.com/invoices"
```

### Dry Run

```powershell
py load_test.py `
  --url "$ApiUrl" `
  --count 10 `
  --rate 5 `
  --workers 5 `
  --dry-run
```

### Example Controlled Load Test

```powershell
py load_test.py `
  --url "$ApiUrl" `
  --count 100 `
  --rate 5 `
  --workers 5
```

### Example High Load Test

```powershell
py load_test.py `
  --url "$ApiUrl" `
  --count 10000 `
  --rate 50 `
  --workers 20
```

Load tests should only be executed against infrastructure that the operator owns or is authorized to test.

Review API Gateway throttling limits and potential AWS costs before executing large workloads.

---

## 17. Infrastructure Cleanup

To avoid unnecessary AWS charges, infrastructure can be removed when the environment is no longer required.

Review the destruction plan:

```bash
cd terraform
terraform plan -destroy
```

Destroy the managed infrastructure only after confirming that required data has been preserved:

```bash
terraform destroy
```

Remote backend resources, retained logs, and other resources outside the managed Terraform state may require separate cleanup.

Do not delete the remote state backend before destroying the infrastructure that depends on it.

---

## 18. AWS Well-Architected Framework Alignment

| Pillar | Implemented Architectural Practices |
|---|---|
| Operational Excellence | Terraform, monitoring, logging, and operational documentation |
| Security | IAM authorization and scoped service permissions |
| Reliability | SQS buffering, retries, DLQ, idempotency, and distributed locking |
| Performance Efficiency | Asynchronous processing and batch execution |
| Cost Optimization | Consumption-based services and direct service integration |
| Sustainability | Reduced reliance on continuously running compute resources |

This project demonstrates selected Well-Architected practices rather than claiming formal AWS Well-Architected certification or a completed production readiness assessment.

---

## 19. Engineering Skills Demonstrated

### Cloud Engineering

- AWS serverless architecture.
- Event-driven system design.
- AWS service integration.
- IAM authentication and authorization.
- Asynchronous workload management.
- Scalability and backpressure.
- Cloud cost modeling.

### DevOps Engineering

- Infrastructure as Code.
- Modular Terraform architecture.
- Remote state management.
- State locking.
- Infrastructure troubleshooting.
- Operational monitoring and alerting.
- Load testing and performance analysis.
- Technical documentation.
- Version-controlled infrastructure.

### Reliability Engineering

- Failure isolation.
- Retry management.
- Idempotent processing.
- Distributed locking.
- Dead Letter Queue management.
- Operational metric interpretation.

---

## 20. Project Status

**Status: Portfolio Implementation Completed**

| Milestone | Status |
|---|---|
| AWS Architecture | Completed |
| SQS and DLQ | Completed |
| Lambda Integration | Completed |
| Retry and Failure Handling | Completed |
| Partial Batch Response | Completed |
| Idempotency and Distributed Locking | Completed |
| API Gateway Integration | Completed |
| IAM Security | Completed |
| Monitoring and Alerting | Completed |
| Terraform Infrastructure as Code | Completed |
| Remote State and State Locking | Completed |
| Load Testing | Completed |
| API Performance Analysis | Completed |
| Cost Analysis | Completed |
| Project Documentation | Completed |

---

## 21. Conclusion

This project demonstrates how AWS-native serverless services can be combined to build a resilient, decoupled, and cost-efficient financial processing platform.

The architecture prioritizes reliability, security, operational visibility, infrastructure automation, and controlled resource consumption.

Through practical implementation, failure testing, Terraform deployment, and controlled API load testing, the project demonstrates engineering decisions relevant to real-world Cloud Engineering and DevOps responsibilities.

---

## Author

**Sadik Gok**

Cloud & DevOps Engineering Portfolio

AWS Certified Solutions Architect – Associate

- GitHub: [github.com/sadikgok](https://github.com/sadikgok)
- Focus Areas: AWS, Terraform, Cloud Architecture, DevOps, Security, Observability, and Infrastructure Automation.

---

*Designed and implemented as a hands-on Cloud Engineering and DevOps portfolio project based on a realistic financial workload scenario.*
