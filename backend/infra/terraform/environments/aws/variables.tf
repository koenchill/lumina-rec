# ---------------------------------------------------------------------------
# General
# ---------------------------------------------------------------------------
variable "aws_region" {
  description = "AWS Region for the whole stack (single Region)."
  type        = string
  default     = "us-east-1"
}

variable "name" {
  description = "Project name, used as a resource name prefix."
  type        = string
  default     = "lumina-rec"
}

variable "environment" {
  description = "Environment name (appended to resource names)."
  type        = string
  default     = "prod"
}

variable "tags" {
  description = "Extra tags applied to every resource."
  type        = map(string)
  default     = {}
}

# ---------------------------------------------------------------------------
# Network
# ---------------------------------------------------------------------------
variable "vpc_cidr" {
  description = "CIDR of the VPC. Two public and two private /24 subnets are carved out of it."
  type        = string
  default     = "10.20.0.0/16"
}

variable "enable_interface_endpoints" {
  description = <<-EOT
    Create interface VPC endpoints (ECR api/dkr, CloudWatch Logs, Secrets Manager).
    They keep AWS API traffic off the NAT gateway but cost roughly 4 x 2 x ~$7/month.
    The S3 gateway endpoint is always created (it is free).
  EOT
  type        = bool
  default     = true
}

# ---------------------------------------------------------------------------
# Edge (DNS, TLS, ALB, WAF)
# ---------------------------------------------------------------------------
variable "domain_name" {
  description = "Public hostname for the API (e.g. api.example.com). Empty = use the ALB DNS name."
  type        = string
  default     = ""
}

variable "route53_zone_id" {
  description = "Route 53 hosted zone ID containing domain_name. Required for the DNS record and the auto-issued certificate."
  type        = string
  default     = ""
}

variable "acm_certificate_arn" {
  description = "Existing ACM certificate ARN for the ALB. Empty = issue one for domain_name (needs route53_zone_id). With neither, the ALB serves plain HTTP (dev only)."
  type        = string
  default     = ""
}

variable "alb_deletion_protection" {
  description = "Protect the ALB from accidental deletion."
  type        = bool
  default     = true
}

variable "waf_rate_limit" {
  description = "Max requests per 5 minutes per client IP before AWS WAF blocks it."
  type        = number
  default     = 2000
}

# ---------------------------------------------------------------------------
# Inference service
# ---------------------------------------------------------------------------
variable "inference_enabled" {
  description = <<-EOT
    Bootstrap switch. false = create all infrastructure but run zero inference tasks
    (there is no approved model to serve yet). Flip to true after training a model and
    setting model_run_id, model_sha256 and inference_image_tag.
  EOT
  type        = bool
  default     = false
}

variable "inference_image_tag" {
  description = "Tag of the inference image in the ECR repository (ECR tags are immutable; use e.g. the git SHA)."
  type        = string
  default     = ""
}

variable "model_run_id" {
  description = "Approved MLflow run ID to serve (MODEL_RUN_ID)."
  type        = string
  default     = ""
}

variable "model_sha256" {
  description = "Expected SHA256 of recommender_model.pt (MODEL_SHA256). The service refuses to start on mismatch."
  type        = string
  default     = ""
}

variable "model_artifact_path" {
  description = "MLflow artifact path of the approved model (MODEL_ARTIFACT_PATH)."
  type        = string
  default     = "approved_model"
}

variable "inference_cpu" {
  description = "Fargate CPU units for each inference task."
  type        = number
  default     = 1024
}

variable "inference_memory" {
  description = "Fargate memory (MiB) for each inference task. PyTorch needs headroom."
  type        = number
  default     = 2048
}

variable "inference_min_count" {
  description = "Minimum inference tasks (2 = one per AZ)."
  type        = number
  default     = 2
}

variable "inference_max_count" {
  description = "Maximum inference tasks when auto scaling."
  type        = number
  default     = 6
}

variable "inference_cpu_target" {
  description = "Target average CPU % for auto scaling."
  type        = number
  default     = 60
}

variable "api_rate_limit" {
  description = "Per-client rate limit enforced inside the app (LUMINA_RATE_LIMIT)."
  type        = string
  default     = "300/minute"
}

# ---------------------------------------------------------------------------
# MLflow and training
# ---------------------------------------------------------------------------
variable "mlflow_image" {
  description = "MLflow server image (same version as docker-compose)."
  type        = string
  default     = "ghcr.io/mlflow/mlflow:v2.12.2"
}

variable "mlflow_cpu" {
  type    = number
  default = 512
}

variable "mlflow_memory" {
  type    = number
  default = 1024
}

variable "internal_domain" {
  description = "Private DNS namespace used for service discovery (MLflow is reachable at mlflow.<this>)."
  type        = string
  default     = "lumina.internal"
}

variable "training_image_tag" {
  description = "Tag of the training image in the ECR 'training' repository (built from app/Dockerfile.training by the Publish images workflow; tags are the 12-character commit SHA)."
  type        = string
  default     = "latest"
}

variable "training_command" {
  description = "Container command for the on-demand training task."
  type        = list(string)
  default     = ["python", "app/scripts/train.py"]
}

variable "training_cpu" {
  type    = number
  default = 2048
}

variable "training_memory" {
  type    = number
  default = 8192
}

# ---------------------------------------------------------------------------
# Database
# ---------------------------------------------------------------------------
variable "db_instance_class" {
  type    = string
  default = "db.t4g.small"
}

variable "db_allocated_storage" {
  description = "Initial storage (GiB). Storage auto scales up to 5x."
  type        = number
  default     = 20
}

variable "db_multi_az" {
  description = "Multi-AZ standby for MLflow metadata (roughly doubles RDS cost)."
  type        = bool
  default     = true
}

variable "db_backup_retention_days" {
  type    = number
  default = 7
}

variable "db_deletion_protection" {
  description = "Protect the database from deletion. Set false (and apply) before terraform destroy."
  type        = bool
  default     = true
}

# ---------------------------------------------------------------------------
# Observability
# ---------------------------------------------------------------------------
variable "log_retention_days" {
  type    = number
  default = 30
}

variable "enable_prometheus" {
  description = "Create an Amazon Managed Prometheus workspace and run an ADOT sidecar that scrapes /metrics."
  type        = bool
  default     = true
}

variable "adot_image" {
  description = "ADOT collector image for the Prometheus sidecar. Pin a version for reproducible deploys."
  type        = string
  default     = "public.ecr.aws/aws-observability/aws-otel-collector:latest"
}

variable "enable_managed_grafana" {
  description = "Create an Amazon Managed Grafana workspace. Requires IAM Identity Center to be enabled in the account."
  type        = bool
  default     = false
}

variable "alarm_email" {
  description = "Email address subscribed to the alarm SNS topic (must confirm the subscription). Empty = topic only."
  type        = string
  default     = ""
}

# ---------------------------------------------------------------------------
# CI/CD
# ---------------------------------------------------------------------------
variable "github_repository" {
  description = "GitHub repo (owner/name) allowed to assume the deploy role via OIDC from the main branch."
  type        = string
  default     = "koenchill/lumina-rec"
}

variable "create_github_oidc_provider" {
  description = "Create the GitHub OIDC identity provider. It is unique per account: set false if it already exists."
  type        = bool
  default     = true
}
