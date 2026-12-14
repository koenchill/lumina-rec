# Lumina Rec

## Purpose

Lumina Rec is a local MLOps recommendation system.

It demonstrates how to train a recommendation model, track experiments, store approved artifacts, load the approved model into an inference API, validate model integrity, and serve predictions through a local Docker Compose stack.

## Repository Layout

The repository follows a three-folder layout. Only tool-required files stay at the root.

| Folder | Contents |
|---|---|
| [`app/`](app/) | ML code (`src/lumina_rec`), training (`scripts/train.py`), data, feature store, notebooks, reports, models, unit tests |
| [`backend/`](backend/) | Inference service, configs, infra (Kubernetes + Terraform), operator scripts, docs, API and load tests |
| [`frontend/`](frontend/) | Reserved for a UI client (none yet) |

Run all commands from the repository root. Details: [`backend/docs/project/repository_structure.md`](backend/docs/project/repository_structure.md).

## Current Capabilities

Lumina Rec currently supports:

- MovieLens matrix factorization model training
- MLflow experiment tracking
- MinIO model artifact storage
- Postgres MLflow metadata storage
- Approved model loading by MLflow run ID
- SHA256 model checksum validation
- FastAPI inference service
- API key authentication
- Rate limiting
- Prometheus metrics
- Structured JSON logs
- Rating prediction with `/predict`
- Top N recommendations with `/recommend`
- Movie title and genre metadata in recommendation responses
- Movie metadata lookup with `/movies/{movie_id}`
- Pytest API tests
- Locust load testing
- Docker Compose local orchestration
- Local Kubernetes inference (Docker Desktop)
- Local Terraform (Kubernetes provider) for inference IaC
- AWS Terraform reference implementation (validated, not applied)

## Current Approved Model

| Field | Value |
|---|---|
| Model name | lumina-rec-movielens-mf |
| Model version | 0.2.0 |
| Dataset | MovieLens latest small |
| Model type | Matrix factorization |
| MLflow run ID | 14eda4cf03bd4d328a3ee791ec9a002f |
| Artifact path | approved_model |
| Model SHA256 | 205de2403fdd84e1826dbde3e2f52470e36198d7c4f4953a5e0118e3040b14cd |
| Test RMSE | 2.0162 |

## AWS Architecture

Target production deployment of Lumina Rec on AWS. Every component maps 1:1 to something
that runs locally today (see the mapping table below), so the same container image and
`/ready` + `/health` contract move to AWS unchanged.

> **Status:** Terraform for this architecture is in
> [`backend/infra/terraform/environments/aws/`](backend/infra/terraform/environments/aws/README.md)
> (validated and plan-tested offline, **never applied**; includes a rough cost estimate).
> The local `environments/dev` root still targets Kubernetes on Docker Desktop.

```mermaid
flowchart LR
    users(["👥 <b>Clients</b><br/>apps · curl · Locust"]):::ext
    devs(["🧑‍💻 <b>Developers</b><br/>GitHub Actions CI/CD"]):::ext

    subgraph aws["☁️  AWS Cloud  ·  one Region"]
        direction LR

        subgraph edgegrp["🌐 Edge & DNS"]
            direction TB
            r53["<b>Route 53</b><br/>DNS"]:::net
            waf["<b>AWS WAF</b><br/>rate limit · OWASP rules"]:::sec
            r53 --> waf
        end

        subgraph vpc["🔒 VPC  ·  2 Availability Zones"]
            direction TB

            subgraph pub["Public subnets"]
                direction LR
                alb["<b>Application<br/>Load Balancer</b><br/>HTTPS · ACM cert"]:::net
                nat["<b>NAT Gateway</b>"]:::net
            end

            subgraph priv["Private subnets  (no public IPs)"]
                direction TB
                subgraph ecs["⚙️ Amazon ECS on Fargate"]
                    direction LR
                    inf["<b>Inference service</b><br/>FastAPI · PyTorch<br/>/predict · /recommend<br/>auto scaling"]:::compute
                    mlf["<b>MLflow server</b><br/>tracking + registry"]:::compute
                    trn["<b>Training task</b><br/>train.py · on demand"]:::compute
                end
                rds[("<b>RDS PostgreSQL</b><br/>Multi-AZ<br/>MLflow metadata")]:::data
            end

            vpce["<b>VPC endpoints</b><br/>S3 · ECR · Logs · Secrets"]:::net
        end

        subgraph reg["📦 Registry & storage"]
            direction TB
            ecr["<b>Amazon ECR</b><br/>inference image<br/>scan on push"]:::compute
            s3[("<b>Amazon S3</b><br/>mlflow-artifacts<br/>approved models · datasets<br/>SSE-KMS · versioned")]:::data
        end

        subgraph secgrp["🛡️ Security & observability"]
            direction TB
            sm["<b>Secrets Manager</b><br/>API key · DB creds"]:::sec
            iam["<b>IAM roles</b><br/>least privilege per task"]:::sec
            cw["<b>CloudWatch</b><br/>JSON logs · alarms"]:::ops
            amp["<b>Managed Prometheus<br/>+ Grafana</b><br/>/metrics"]:::ops
        end
    end

    users -->|HTTPS| r53
    waf --> alb
    alb -->|"/predict · /recommend"| inf
    inf -->|"load approved run ID<br/>+ SHA256 verify"| mlf
    inf -->|"artifacts"| vpce
    mlf --> rds
    mlf --> vpce
    trn -->|"log runs & metrics"| mlf
    trn -->|"dataset · model"| vpce
    vpce --> s3
    vpce --> ecr
    ecr -.->|"pull image"| inf
    sm -.->|"inject secrets"| inf
    sm -.-> mlf
    iam -.-> ecs
    inf -->|"logs"| cw
    inf -->|"metrics"| amp
    devs -->|"OIDC · build & push"| ecr
    devs -->|"Terraform apply"| ecs

    classDef compute fill:#ED7100,stroke:#B35400,color:#fff,stroke-width:2px
    classDef data fill:#3F8624,stroke:#2B5C19,color:#fff,stroke-width:2px
    classDef net fill:#8C4FFF,stroke:#5F2FBF,color:#fff,stroke-width:2px
    classDef sec fill:#DD344C,stroke:#A3202F,color:#fff,stroke-width:2px
    classDef ops fill:#E7157B,stroke:#A80D58,color:#fff,stroke-width:2px
    classDef ext fill:#232F3E,stroke:#111922,color:#fff,stroke-width:2px

    style aws fill:#F7F9FB,stroke:#232F3E,stroke-width:3px,color:#232F3E
    style vpc fill:#EFF4FF,stroke:#8C4FFF,stroke-width:2px,stroke-dasharray:6 4,color:#232F3E
    style pub fill:#F3EBFF,stroke:#8C4FFF,color:#232F3E
    style priv fill:#FFF6EC,stroke:#ED7100,color:#232F3E
    style ecs fill:#FFE9D2,stroke:#ED7100,color:#232F3E
    style edgegrp fill:#F3EBFF,stroke:#8C4FFF,color:#232F3E
    style reg fill:#EAF6E4,stroke:#3F8624,color:#232F3E
    style secgrp fill:#FDECEF,stroke:#DD344C,color:#232F3E
```

### Model Lifecycle on AWS

```mermaid
flowchart LR
    A["🗂️ <b>Dataset</b><br/>MovieLens in S3"]:::data
    B["🏋️ <b>Train</b><br/>ECS task<br/>app/scripts/train.py"]:::compute
    C["📈 <b>Track</b><br/>MLflow run<br/>metrics · RMSE"]:::compute
    D["🧾 <b>Store</b><br/>S3 artifacts<br/>+ manifest SHA256"]:::data
    E["✅ <b>Approve</b><br/>pin MODEL_RUN_ID<br/>+ MODEL_SHA256"]:::sec
    F["🚀 <b>Deploy</b><br/>Terraform → ECS<br/>rolling update"]:::net
    G["🔎 <b>Serve & watch</b><br/>ALB → FastAPI<br/>CloudWatch · Prometheus"]:::ops

    A --> B --> C --> D --> E --> F --> G
    G -. "drift / errors → retrain" .-> B

    classDef compute fill:#ED7100,stroke:#B35400,color:#fff,stroke-width:2px
    classDef data fill:#3F8624,stroke:#2B5C19,color:#fff,stroke-width:2px
    classDef net fill:#8C4FFF,stroke:#5F2FBF,color:#fff,stroke-width:2px
    classDef sec fill:#DD344C,stroke:#A3202F,color:#fff,stroke-width:2px
    classDef ops fill:#E7157B,stroke:#A80D58,color:#fff,stroke-width:2px
```

### Local to AWS Mapping

| Local today | AWS target | Why |
|---|---|---|
| Docker Compose `inference` / Kubernetes Deployment | **ECS on Fargate** service behind an **ALB** | Same container image, no servers to patch, auto scaling |
| `mlflow` container | **ECS on Fargate** service (internal only) | Tracking + registry stay private to the VPC |
| `minio` (+ `minio-init` bucket) | **Amazon S3** (`mlflow-artifacts`) | Native S3 API, so `MLFLOW_S3_ENDPOINT_URL` is simply dropped |
| `postgres` container | **RDS for PostgreSQL** (Multi-AZ) | Managed backups and failover for MLflow metadata |
| `.env` (`API_KEY`, DB creds) | **Secrets Manager** | No secrets in images, repos, or task definitions |
| `lumina.ps1` / Terraform local module | **Terraform** AWS environment root | Separate `environments/aws` root (flat, not the local Kubernetes modules); same inputs: image, model pin, API key |
| Prometheus `/metrics`, JSON logs | **Managed Prometheus + Grafana**, **CloudWatch Logs** | Existing telemetry works unchanged |
| GitHub Actions `ci.yml` | GitHub Actions + **OIDC** to **ECR** | No long-lived AWS keys in CI |

### Design Principles

- **Private by default:** only the ALB is public; inference, MLflow, and RDS live in private subnets and reach AWS APIs through VPC endpoints.
- **Integrity-gated serving:** the inference service only loads the pinned `MODEL_RUN_ID` after the artifact manifest and `MODEL_SHA256` verify.
- **Least privilege:** one IAM task role per service (inference is read-only on the approved model prefix; training can write artifacts).
- **Encrypted and recoverable:** S3 with SSE-KMS and versioning, RDS Multi-AZ with automated backups.
- **Reproducible:** infrastructure as Terraform, images scanned on push to ECR, deploys via CI with OIDC.

## Local Services

Core stack (`docker compose up` / `.\backend\scripts\lumina.ps1 up`):

| Service | Purpose | Local URL |
|---|---|---|
| Inference API | Serves predictions, recommendations, and movie metadata | http://localhost:8001 |
| MLflow | Tracks experiments and approved artifacts | http://localhost:5000 |
| MinIO | Stores MLflow artifacts | http://localhost:9001 |
| Postgres | Stores MLflow metadata | localhost:5433 |

Optional placeholders (`docker compose --profile extras up -d`):

| Service | Purpose | Local URL |
|---|---|---|
| Redis | Future cache placeholder | localhost:6379 |
| Keycloak | Future identity provider placeholder | http://localhost:8082 |
| LocalStack | Future AWS local development placeholder | http://localhost:4566 |

## Common Commands

```powershell
.\backend\scripts\lumina.ps1 up
.\backend\scripts\lumina.ps1 ready
.\backend\scripts\lumina.ps1 predict
.\backend\scripts\lumina.ps1 recommend
.\backend\scripts\lumina.ps1 movie
.\backend\scripts\lumina.ps1 test
.\backend\scripts\lumina.ps1 load-test
```

### Kubernetes / Terraform (local inference)

Compose keeps MLflow/MinIO/Postgres; Kubernetes serves inference on port-forward `:8002`.
Prefer Terraform for the K8s workload:

```powershell
.\backend\scripts\terraform.ps1 apply
kubectl -n lumina-rec port-forward svc/inference 8002:8000
```

See [`backend/infra/README.md`](backend/infra/README.md).

## API Examples

### Predict a Movie Rating

Request:

```json
{
  "user_id": 1,
  "movie_id": 1
}
```

Response fields:

```text
predicted_rating
user_id
movie_id
model_name
model_version
request_id
latency_ms
```

### Get Top N Recommendations

Request:

```json
{
  "user_id": 1,
  "top_n": 10
}
```

Response example:

```json
{
  "user_id": 1,
  "recommendations": [
    {
      "movie_id": 2,
      "title": "Jumanji (1995)",
      "genres": "Adventure|Children|Fantasy",
      "predicted_rating": 5.0
    }
  ],
  "model_name": "lumina-rec-movielens-mf",
  "model_version": "0.2.0",
  "request_id": "example-request-id",
  "latency_ms": 3.83
}
```

### Look Up Movie Metadata

Request:

```http
GET /movies/1
```

Response:

```json
{
  "movie_id": 1,
  "title": "Toy Story (1995)",
  "genres": "Adventure|Animation|Children|Comedy|Fantasy"
}
```

## Local Runtime Values

Set these in `.env`.

Do not commit `.env`.

```env
AWS_ACCESS_KEY_ID=minio
AWS_SECRET_ACCESS_KEY=minio123
MLFLOW_S3_ENDPOINT_URL=http://localhost:9000
MLFLOW_TRACKING_URI=http://localhost:5000
MLFLOW_EXPERIMENT_NAME=lumina-rec-recommender

LUMINA_API_KEY=local-dev-api-key
LUMINA_RATE_LIMIT=300/minute

MODEL_RUN_ID=14eda4cf03bd4d328a3ee791ec9a002f
MODEL_SHA256=205de2403fdd84e1826dbde3e2f52470e36198d7c4f4953a5e0118e3040b14cd
MODEL_ARTIFACT_PATH=approved_model
```

## Quick Validation

Run:

```powershell
.\backend\scripts\lumina.ps1 ready
.\backend\scripts\lumina.ps1 predict
.\backend\scripts\lumina.ps1 recommend
.\backend\scripts\lumina.ps1 movie
.\backend\scripts\lumina.ps1 test
```

Expected result:

- `/ready` returns approved model metadata and checksum status
- `/predict` returns a rating prediction
- `/recommend` returns recommendations with movie title and genre metadata
- `/movies/{movie_id}` returns title and genre metadata
- API tests pass

## Project Documentation

Start at [backend/docs/README.md](backend/docs/README.md). Key entry points:

| Document | Purpose |
|---|---|
| [Architecture](backend/docs/architecture/architecture.md) | Local MLOps architecture and service flow |
| [API Contract](backend/docs/api/api_contract.md) | Endpoints, headers, request/response shapes |
| [Repository Structure](backend/docs/project/repository_structure.md) | Folders and ownership after reorg |
| [Model Card](backend/docs/mlops/model_card.md) | Approved MovieLens model |
| [Runbook Quickstart](backend/docs/operations/runbook_quickstart.md) | Fastest local validation path |
| [Developer Setup](backend/docs/operations/developer_setup.md) | Local setup steps |
| [Security Controls](backend/docs/security/security_controls.md) | Implemented controls |
| [Threat Model](backend/docs/security/threat_model.md) | Threats and mitigations |
| [Project Status](backend/docs/project/project_status.md) | Current state and next steps |
| [Next Steps / Plans](backend/docs/plans/) | Future engineering work |

## Files Not To Commit

```text
.env
.venv/
app/models/approved/
app/models/*.pt
app/models/*.json
app/models/*.csv
backend/tests/load/load_test_report.html
__pycache__/
*.pyc
.pytest_cache/
```

## Next Build Task

Default approved model selection to MLflow Model Registry alias.