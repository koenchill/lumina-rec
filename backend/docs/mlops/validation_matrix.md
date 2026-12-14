# Validation Matrix

## Purpose

This file maps validation checks to commands and expected outcomes.

| Area | Command | Expected Result |
|---|---|---|
| Health | `.\backend\scripts\lumina.ps1 health` | status ok |
| Readiness | `.\backend\scripts\lumina.ps1 ready` | approved model metadata |
| Prediction | `.\backend\scripts\lumina.ps1 predict` | predicted rating response |
| Recommendation | `.\backend\scripts\lumina.ps1 recommend` | recommendations response |
| Movie lookup | `.\backend\scripts\lumina.ps1 movie` | movie title and genres |
| Metrics | `.\backend\scripts\lumina.ps1 metrics` | Prometheus metrics |
| Tests | `.\backend\scripts\lumina.ps1 test` | all tests pass |
| Load test | `.\backend\scripts\lumina.ps1 load-test` | 0 failures |
| MLflow | `Invoke-WebRequest -Uri http://localhost:5000 -UseBasicParsing` | StatusCode 200 |
| MinIO bucket | `docker compose exec minio mc ls local` | mlflow-artifacts exists |

## Release Gate

Before closing a work session, run:

```powershell
.\backend\scripts\lumina.ps1 ready
.\backend\scripts\lumina.ps1 predict
.\backend\scripts\lumina.ps1 recommend
.\backend\scripts\lumina.ps1 movie
.\backend\scripts\lumina.ps1 test
git status