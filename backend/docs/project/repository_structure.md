# Repository Structure

## Purpose

This file explains the main folders and files in Lumina Rec after the `frontend` / `backend` / `app` consolidation.

## Structure

```text
lumina-rec/
├── app/                        # ML code, data, and artifacts
│   ├── src/lumina_rec/         # shared Python library (models, evaluation, registry, validation)
│   ├── scripts/train.py        # training job entrypoint
│   ├── data/                   # raw/ and processed/ (gitignored)
│   ├── feature-store/          # Feast definitions
│   ├── models/                 # generated local artifacts (gitignored)
│   ├── notebooks/
│   ├── reports/                # templates and generated reports
│   └── tests/unit/             # unit tests for the shared library
├── backend/                    # serving, platform, docs, and ops
│   ├── services/inference/     # FastAPI app, Dockerfile, requirements
│   ├── configs/                # approved model config
│   ├── infra/                  # k8s manifests and Terraform
│   ├── scripts/                # PowerShell operator scripts
│   ├── docs/                   # architecture, api, mlops, operations, security, plans, project
│   └── tests/                  # inference/ (API) and load/ (Locust)
├── frontend/                   # reserved for a UI client (see frontend/README.md)
├── .github/workflows/ci.yml
├── docker-compose.yml          # stays at root: compose project root and build context
├── Makefile
├── pyproject.toml
├── README.md
└── uv.lock
```

## Key Runtime Files

| File | Purpose |
|---|---|
| `app/src/lumina_rec/` | Shared model, evaluation, registry, and validation code |
| `app/scripts/train.py` | Trains the MovieLens recommender and logs approved artifacts to MLflow |
| `backend/services/inference/app/main.py` | FastAPI inference application |
| `backend/services/inference/Dockerfile` | Builds the inference container |
| `backend/scripts/lumina.ps1` | Windows task runner |
| `docker-compose.yml` | Local service orchestration |
| `backend/tests/inference/test_api.py` | API tests |
| `app/tests/unit/` | Unit tests for shared library code |
| `backend/tests/load/locustfile.py` | Load test |

## Documentation Layout

| Folder | Purpose |
|---|---|
| `backend/docs/architecture/` | System design, data flow, ADRs |
| `backend/docs/api/` | API contract, examples, OpenAPI notes |
| `backend/docs/mlops/` | Model card, promotion, rollback, testing |
| `backend/docs/operations/` | Setup, runbooks, env vars, commands |
| `backend/docs/security/` | Threat model, controls, access |
| `backend/docs/plans/` | Future work (not current product truth) |
| `backend/docs/project/` | Status, handoff, roadmap, review guides |

## Generated Files Not Committed

| Path | Reason |
|---|---|
| `.env` | Local secrets and runtime values |
| `.venv/` | Local Python environment |
| `__pycache__/` | Python bytecode cache |
| `app/models/*` (except README) | Training output and download cache |
| `backend/tests/load/load_test_report.html` | Generated load test report |
| `.pytest_cache/` | Pytest cache |

## Current Approved Model

| Field | Value |
|---|---|
| Model name | lumina-rec-movielens-mf |
| Model version | 0.2.0 |
| MLflow run ID | 14eda4cf03bd4d328a3ee791ec9a002f |
| Artifact path | approved_model |
| Model SHA256 | 205de2403fdd84e1826dbde3e2f52470e36198d7c4f4953a5e0118e3040b14cd |
| Test RMSE | 2.0162 |
