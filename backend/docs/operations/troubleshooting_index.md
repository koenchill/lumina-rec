# Troubleshooting Index

## Purpose

This file points to troubleshooting resources.

## Common Problems

| Problem | Start Here |
|---|---|
| Inference not ready | backend/docs/operations/incident_response_runbook.md |
| Wrong model loaded | backend/docs/mlops/model_rollback_procedure.md |
| MLflow not reachable | backend/docs/operations/runbook_quickstart.md |
| MinIO bucket missing | backend/scripts/create_minio_bucket.ps1 |
| Tests failing | backend/docs/mlops/testing_strategy.md |
| Docker issues | backend/docs/operations/docker_cleanup.md |
| Bad API key | backend/docs/plans/api_security_plan.md |
| Checksum failure | backend/docs/mlops/model_rollback_procedure.md |
| Unknown movie or user | backend/docs/architecture/data_dictionary.md |
| Git confusion | backend/docs/operations/git_workflow.md |

## First Commands To Run

```powershell
docker compose ps
docker compose logs inference --tail=120
.\backend\scripts\lumina.ps1 ready
.\backend\scripts\lumina.ps1 test
git status