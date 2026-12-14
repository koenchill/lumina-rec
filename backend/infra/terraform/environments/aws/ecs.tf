# ECS on Fargate: MLflow (internal), inference (behind the ALB) and an on-demand
# training task definition.

resource "aws_ecs_cluster" "main" {
  name = local.name

  setting {
    name  = "containerInsights"
    value = "enabled"
  }
}

resource "aws_ecs_cluster_capacity_providers" "main" {
  cluster_name       = aws_ecs_cluster.main.name
  capacity_providers = ["FARGATE"]
}

resource "aws_cloudwatch_log_group" "this" {
  for_each = toset(["inference", "mlflow", "training"])

  name              = "/ecs/${local.name}/${each.key}"
  retention_in_days = var.log_retention_days
}

# ---------------------------------------------------------------------------
# Service discovery: MLflow is reachable inside the VPC as mlflow.<internal_domain>
# ---------------------------------------------------------------------------
resource "aws_service_discovery_private_dns_namespace" "main" {
  name = var.internal_domain
  vpc  = aws_vpc.main.id
}

resource "aws_service_discovery_service" "mlflow" {
  name = "mlflow"

  dns_config {
    namespace_id   = aws_service_discovery_private_dns_namespace.main.id
    routing_policy = "MULTIVALUE"

    dns_records {
      ttl  = 10
      type = "A"
    }
  }

  health_check_custom_config {
    failure_threshold = 1
  }
}

locals {
  mlflow_tracking_uri = "http://mlflow.${var.internal_domain}:5000"

  # Mirrors the docker-compose MLflow entrypoint. The DB password comes from Secrets
  # Manager as $DB_PASSWORD and is expanded by the shell at container start.
  mlflow_start_script = <<-EOT
    pip install --no-cache-dir psycopg2-binary boto3 &&
    mlflow server \
      --host 0.0.0.0 \
      --port 5000 \
      --backend-store-uri postgresql://${aws_db_instance.mlflow.username}:$DB_PASSWORD@${aws_db_instance.mlflow.address}:5432/${aws_db_instance.mlflow.db_name} \
      --default-artifact-root s3://${aws_s3_bucket.artifacts.bucket}
  EOT

  log_options = { for k, v in aws_cloudwatch_log_group.this : k => {
    "awslogs-group"         = v.name
    "awslogs-region"        = var.aws_region
    "awslogs-stream-prefix" = k
  } }
}

# ---------------------------------------------------------------------------
# MLflow tracking server (internal only)
# ---------------------------------------------------------------------------
resource "aws_ecs_task_definition" "mlflow" {
  family                   = "${local.name}-mlflow"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = var.mlflow_cpu
  memory                   = var.mlflow_memory
  execution_role_arn       = aws_iam_role.execution.arn
  task_role_arn            = aws_iam_role.mlflow.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  container_definitions = jsonencode([{
    name       = "mlflow"
    image      = var.mlflow_image
    essential  = true
    entryPoint = ["/bin/sh", "-c"]
    command    = [local.mlflow_start_script]

    portMappings = [{ containerPort = 5000, protocol = "tcp" }]
    secrets      = [{ name = "DB_PASSWORD", valueFrom = aws_secretsmanager_secret.db_password.arn }]

    healthCheck = {
      command     = ["CMD", "python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:5000/')"]
      interval    = 15
      timeout     = 5
      retries     = 5
      startPeriod = 90
    }

    logConfiguration = { logDriver = "awslogs", options = local.log_options["mlflow"] }
  }])
}

resource "aws_ecs_service" "mlflow" {
  name            = "mlflow"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.mlflow.arn
  desired_count   = 1
  launch_type     = "FARGATE"

  deployment_minimum_healthy_percent = 0
  deployment_maximum_percent         = 100

  network_configuration {
    subnets          = aws_subnet.private[*].id
    security_groups  = [aws_security_group.mlflow.id]
    assign_public_ip = false
  }

  service_registries {
    registry_arn = aws_service_discovery_service.mlflow.arn
  }

  depends_on = [aws_nat_gateway.main, aws_vpc_security_group_egress_rule.tasks_all]
}

# ---------------------------------------------------------------------------
# Inference service (behind the ALB)
# ---------------------------------------------------------------------------
locals {
  inference_image = "${aws_ecr_repository.this["inference"].repository_url}:${var.inference_image_tag}"

  # ADOT collector config: scrape the app's /metrics on localhost (same task network
  # namespace) and remote-write to Amazon Managed Prometheus with SigV4.
  adot_config = var.enable_prometheus ? yamlencode({
    extensions = {
      sigv4auth = { region = var.aws_region, service = "aps" }
    }
    receivers = {
      prometheus = {
        config = {
          scrape_configs = [{
            job_name        = "lumina-inference"
            scrape_interval = "30s"
            metrics_path    = "/metrics"
            static_configs  = [{ targets = ["127.0.0.1:8000"] }]
          }]
        }
      }
    }
    exporters = {
      prometheusremotewrite = {
        endpoint = "${aws_prometheus_workspace.main[0].prometheus_endpoint}api/v1/remote_write"
        auth     = { authenticator = "sigv4auth" }
      }
    }
    service = {
      extensions = ["sigv4auth"]
      pipelines = {
        metrics = { receivers = ["prometheus"], exporters = ["prometheusremotewrite"] }
      }
    }
  }) : ""

  inference_container = {
    name         = "inference"
    image        = local.inference_image
    essential    = true
    portMappings = [{ containerPort = 8000, protocol = "tcp" }]

    # No MLFLOW_S3_ENDPOINT_URL and no static AWS keys: boto3 uses real S3 through the
    # task role.
    environment = [
      { name = "MLFLOW_TRACKING_URI", value = local.mlflow_tracking_uri },
      { name = "MODEL_RUN_ID", value = var.model_run_id },
      { name = "MODEL_SHA256", value = var.model_sha256 },
      { name = "MODEL_ARTIFACT_PATH", value = var.model_artifact_path },
      { name = "USE_MODEL_REGISTRY", value = "false" },
      { name = "LUMINA_RATE_LIMIT", value = var.api_rate_limit },
      { name = "AWS_DEFAULT_REGION", value = var.aws_region },
    ]
    secrets = [{ name = "LUMINA_API_KEY", valueFrom = aws_secretsmanager_secret.api_key.arn }]

    healthCheck = {
      command     = ["CMD", "python", "-c", "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8000/health')"]
      interval    = 15
      timeout     = 5
      retries     = 5
      startPeriod = 120
    }

    logConfiguration = { logDriver = "awslogs", options = local.log_options["inference"] }
  }

  adot_container = {
    name      = "adot-collector"
    image     = var.adot_image
    essential = false
    # The collector reads its pipeline from this env var (no config file needed).
    environment      = [{ name = "AOT_CONFIG_CONTENT", value = local.adot_config }]
    logConfiguration = { logDriver = "awslogs", options = merge(local.log_options["inference"], { "awslogs-stream-prefix" = "adot" }) }
  }
}

resource "aws_ecs_task_definition" "inference" {
  family                   = "${local.name}-inference"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = var.inference_cpu
  memory                   = var.inference_memory
  execution_role_arn       = aws_iam_role.execution.arn
  task_role_arn            = aws_iam_role.inference.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  container_definitions = jsonencode(concat(
    [local.inference_container],
    var.enable_prometheus ? [local.adot_container] : [],
  ))
}

resource "aws_ecs_service" "inference" {
  name            = "inference"
  cluster         = aws_ecs_cluster.main.id
  task_definition = aws_ecs_task_definition.inference.arn
  desired_count   = var.inference_enabled ? var.inference_min_count : 0
  launch_type     = "FARGATE"

  # Model load (download + checksum + manifest) happens at startup.
  health_check_grace_period_seconds = 180

  deployment_minimum_healthy_percent = 100
  deployment_maximum_percent         = 200

  deployment_circuit_breaker {
    enable   = true
    rollback = true
  }

  network_configuration {
    subnets          = aws_subnet.private[*].id
    security_groups  = [aws_security_group.inference.id]
    assign_public_ip = false
  }

  load_balancer {
    target_group_arn = aws_lb_target_group.inference.arn
    container_name   = "inference"
    container_port   = 8000
  }

  # Auto scaling owns the task count after creation.
  lifecycle {
    ignore_changes = [desired_count]

    precondition {
      condition     = !var.inference_enabled || (var.model_run_id != "" && var.model_sha256 != "" && var.inference_image_tag != "")
      error_message = "inference_enabled = true requires model_run_id, model_sha256 and inference_image_tag. The service only serves a pinned, checksum-verified model."
    }
  }

  depends_on = [
    aws_lb_listener.http,
    aws_lb_listener.https,
    aws_lb_listener_rule.block_metrics,
    aws_ecs_service.mlflow,
    aws_nat_gateway.main,
    aws_vpc_security_group_egress_rule.tasks_all,
  ]
}

resource "aws_appautoscaling_target" "inference" {
  service_namespace  = "ecs"
  scalable_dimension = "ecs:service:DesiredCount"
  resource_id        = "service/${aws_ecs_cluster.main.name}/${aws_ecs_service.inference.name}"
  min_capacity       = var.inference_enabled ? var.inference_min_count : 0
  max_capacity       = var.inference_enabled ? var.inference_max_count : 0
}

resource "aws_appautoscaling_policy" "inference_cpu" {
  name               = "${local.name}-inference-cpu"
  policy_type        = "TargetTrackingScaling"
  service_namespace  = aws_appautoscaling_target.inference.service_namespace
  scalable_dimension = aws_appautoscaling_target.inference.scalable_dimension
  resource_id        = aws_appautoscaling_target.inference.resource_id

  target_tracking_scaling_policy_configuration {
    target_value       = var.inference_cpu_target
    scale_in_cooldown  = 300
    scale_out_cooldown = 60

    predefined_metric_specification {
      predefined_metric_type = "ECSServiceAverageCPUUtilization"
    }
  }
}

# ---------------------------------------------------------------------------
# Training: task definition only. Run on demand, e.g.
#   aws ecs run-task --cluster <cluster> --launch-type FARGATE --task-definition <family> \
#     --network-configuration "awsvpcConfiguration={subnets=[...],securityGroups=[...]}"
# (see the `run_training_command` output). No service, so it costs nothing while idle.
# ---------------------------------------------------------------------------
resource "aws_ecs_task_definition" "training" {
  family                   = "${local.name}-training"
  requires_compatibilities = ["FARGATE"]
  network_mode             = "awsvpc"
  cpu                      = var.training_cpu
  memory                   = var.training_memory
  execution_role_arn       = aws_iam_role.execution.arn
  task_role_arn            = aws_iam_role.training.arn

  runtime_platform {
    operating_system_family = "LINUX"
    cpu_architecture        = "X86_64"
  }

  container_definitions = jsonencode([{
    name      = "training"
    image     = "${aws_ecr_repository.this["training"].repository_url}:${var.training_image_tag}"
    essential = true
    command   = var.training_command

    environment = [
      { name = "MLFLOW_TRACKING_URI", value = local.mlflow_tracking_uri },
      { name = "AWS_DEFAULT_REGION", value = var.aws_region },
    ]

    logConfiguration = { logDriver = "awslogs", options = local.log_options["training"] }
  }])
}
