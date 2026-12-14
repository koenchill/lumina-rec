# Tests

## Purpose

Validation tests for Lumina Rec.

## Layout

| Folder | Purpose |
|---|---|
| `app/tests/unit/` | Shared library tests (evaluation, validation, registry) |
| `backend/tests/inference/` | FastAPI endpoint tests |
| `backend/tests/load/` | Locust load tests |

## Run Tests

```powershell
.\backend\scripts\lumina.ps1 test
```

Or directly:

```powershell
pytest app/tests/unit -q
pytest backend/tests/inference/test_api.py
```

Inference API tests require the approved model to load (local MLflow stack or cached artifacts under `app/models/approved/`).
