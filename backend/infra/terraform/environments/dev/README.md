# Dev Environment

## Purpose

Terraform root module for the local/dev Lumina Rec inference stack.

## Usage

From repo root:

```powershell
.\backend\scripts\terraform.ps1 write-tfvars
.\backend\scripts\terraform.ps1 init
.\backend\scripts\terraform.ps1 apply
```

See [`../../README.md`](../../README.md) for prerequisites and validation.
