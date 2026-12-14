output "api_url" {
  description = "Base URL of the inference API."
  value       = local.has_domain ? "${local.https_enabled ? "https" : "http"}://${var.domain_name}" : "${local.https_enabled ? "https" : "http"}://${aws_lb.main.dns_name}"
}

output "alb_dns_name" {
  value = aws_lb.main.dns_name
}

output "ecr_repository_urls" {
  description = "Push images here (tags are immutable; use unique tags such as the git SHA)."
  value       = { for k, repo in aws_ecr_repository.this : k => repo.repository_url }
}

output "artifact_bucket" {
  value = aws_s3_bucket.artifacts.bucket
}

output "mlflow_tracking_uri_internal" {
  description = "Only resolvable inside the VPC."
  value       = local.mlflow_tracking_uri
}

output "ecs_cluster" {
  value = aws_ecs_cluster.main.name
}

output "inference_service" {
  value = aws_ecs_service.inference.name
}

output "api_key_secret_arn" {
  description = "Secrets Manager secret holding the API key. Fetch with: aws secretsmanager get-secret-value --secret-id <arn> --query SecretString --output text"
  value       = aws_secretsmanager_secret.api_key.arn
}

output "github_deploy_role_arn" {
  description = "Role for GitHub Actions (aws-actions/configure-aws-credentials) to push images and roll the service."
  value       = aws_iam_role.github_deploy.arn
}

output "prometheus_workspace_id" {
  value = var.enable_prometheus ? aws_prometheus_workspace.main[0].id : null
}

output "grafana_workspace_url" {
  value = var.enable_managed_grafana ? aws_grafana_workspace.main[0].endpoint : null
}

output "run_training_command" {
  description = "Start a one-off training run (requires a training image in the ECR 'training' repository)."
  value       = <<-EOT
    aws ecs run-task --region ${var.aws_region} --cluster ${aws_ecs_cluster.main.name} --launch-type FARGATE \
      --task-definition ${aws_ecs_task_definition.training.family} \
      --network-configuration "awsvpcConfiguration={subnets=[${join(",", aws_subnet.private[*].id)}],securityGroups=[${aws_security_group.training.id}],assignPublicIp=DISABLED}"
  EOT
}
