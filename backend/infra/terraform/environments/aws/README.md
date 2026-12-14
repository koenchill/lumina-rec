# AWS environment (reference implementation)

Terraform for the architecture in the root [README](../../../../../README.md#aws-architecture):
Route 53 + WAF + ALB in front of ECS Fargate (inference, MLflow, on-demand training), RDS
PostgreSQL, S3, ECR, Secrets Manager, KMS, VPC endpoints, CloudWatch, Managed Prometheus, and a
GitHub OIDC deploy role.

> **Status: validated, never applied.** `terraform validate` and the offline plan tests pass.
> Nothing has been created in a real AWS account, so expect to fix provider/IAM details on the
> first real `plan`/`apply`. Review the plan before applying: this creates billable resources.

## What is and is not covered

| Covered | Not covered yet |
|---|---|
| VPC (2 AZ), NAT, endpoints, security groups | A **training Dockerfile**: the `training` ECR repo and task definition exist, but no image is built for it |
| ALB, optional ACM cert + Route 53 record, WAF | CI job that builds and pushes the inference image to ECR (the OIDC role exists) |
| ECS: MLflow, inference + auto scaling, training task def | Remote state bucket/lock table (example in `versions.tf`) |
| RDS, S3 (SSE-KMS, versioned), ECR (scan on push) | Multi-process Prometheus metrics (uvicorn runs 2 workers; each scrape sees one worker) |
| Secrets Manager, least-privilege IAM per task | `terraform apply` from CI (the deploy role is deliberately image-push and roll-out only) |
| CloudWatch alarms, Managed Prometheus (+ optional Grafana) | |

## Deploy in two phases

The inference service refuses to start without a pinned, checksum-verified model, and no model
exists until you have trained one. So the stack is brought up in two steps.

**Phase 1: infrastructure, zero inference tasks** (`inference_enabled = false`, the default)

```powershell
cd backend/infra/terraform/environments/aws
cp terraform.tfvars.example terraform.tfvars   # edit
terraform init
terraform plan
terraform apply
```

Then push images to the ECR repositories (`terraform output ecr_repository_urls`; tags are
immutable, use e.g. the git SHA) and train a model with `terraform output run_training_command`.

**Phase 2: serve the approved model**

Set `inference_enabled = true`, `inference_image_tag`, `model_run_id` and `model_sha256` in
`terraform.tfvars` and apply again. A `precondition` blocks the apply if any pin is missing.

Fetch the API key: `terraform output api_key_secret_arn`, then
`aws secretsmanager get-secret-value --secret-id <arn> --query SecretString --output text`.

## Rough cost (estimate)

us-east-1 on-demand list prices, 730 h/month, excluding data transfer, WAF requests and logs.
Check the AWS Pricing Calculator before applying.

| Item | ~USD/month |
|---|---|
| NAT gateway | 33 |
| 4 interface endpoints x 2 AZ | 58 |
| ALB | 20 |
| WAF (ACL + 3 rules) | 9 |
| RDS db.t4g.small Multi-AZ + storage | 50 |
| MLflow Fargate (0.5 vCPU / 1 GB) | 18 |
| 2 inference tasks (1 vCPU / 2 GB each) | 72 |
| KMS, Secrets Manager, logs, Prometheus | ~10 |
| **Everything on** | **~270** |
| Bootstrap (no inference tasks) | ~190 |

Cheaper variants (see `terraform.tfvars.example`): `enable_interface_endpoints = false`
(-58, AWS API traffic goes through the NAT), `db_multi_az = false` (-25, no automatic
failover), `inference_min_count = 1` (-36). That is roughly **$150/month**.

## Design notes

- **Private by default.** Only the ALB is public. Tasks and RDS are in private subnets; the SG
  chain is ALB -> inference -> MLflow -> RDS, nothing else.
- **`/metrics` is blocked at the ALB** (404). The in-task ADOT sidecar scrapes it on localhost.
- **No static AWS keys.** The compose-only `MLFLOW_S3_ENDPOINT_URL` and `minio` credentials are
  not set; boto3 uses the task role against real S3. Inference has read-only S3 access.
- **One NAT gateway.** Cheaper, but outbound traffic (image pull from ghcr.io, PyPI, AMP write)
  is not AZ-redundant. Running tasks keep serving if that AZ fails; new tasks cannot start.
- **MLflow mirrors docker-compose.** It installs `psycopg2-binary` at start-up (needs the NAT).
  Bake your own image for faster, reproducible starts.
- **Secrets in state.** Terraform generates the DB password and API key, so they are in the state
  file. Use an encrypted, access-controlled backend.
- **Deletion protection** is on for the ALB and RDS. Set `alb_deletion_protection = false` and
  `db_deletion_protection = false` and apply before `terraform destroy`.

## Tests

Offline plan tests with mocked providers (no credentials, no cost):

```powershell
terraform init -backend=false
terraform test
```

They check the logic (bootstrap runs zero tasks, HTTPS wiring, the model-pin precondition, the
cost levers), not real AWS behaviour.
