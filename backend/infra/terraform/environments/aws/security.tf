# Security groups. Only the ALB is reachable from the internet; every other tier only
# accepts traffic from the tier in front of it.

resource "aws_security_group" "alb" {
  name_prefix = "${local.name}-alb-"
  description = "Public ALB"
  vpc_id      = aws_vpc.main.id

  lifecycle { create_before_destroy = true }
}

resource "aws_security_group" "inference" {
  name_prefix = "${local.name}-inference-"
  description = "Inference tasks"
  vpc_id      = aws_vpc.main.id

  lifecycle { create_before_destroy = true }
}

resource "aws_security_group" "mlflow" {
  name_prefix = "${local.name}-mlflow-"
  description = "MLflow tracking server"
  vpc_id      = aws_vpc.main.id

  lifecycle { create_before_destroy = true }
}

resource "aws_security_group" "training" {
  name_prefix = "${local.name}-training-"
  description = "On-demand training tasks"
  vpc_id      = aws_vpc.main.id

  lifecycle { create_before_destroy = true }
}

resource "aws_security_group" "rds" {
  name_prefix = "${local.name}-rds-"
  description = "MLflow metadata database"
  vpc_id      = aws_vpc.main.id

  lifecycle { create_before_destroy = true }
}

resource "aws_security_group" "endpoints" {
  name_prefix = "${local.name}-vpce-"
  description = "Interface VPC endpoints"
  vpc_id      = aws_vpc.main.id

  lifecycle { create_before_destroy = true }
}

# --- Ingress ---------------------------------------------------------------
resource "aws_vpc_security_group_ingress_rule" "alb_https" {
  security_group_id = aws_security_group.alb.id
  description       = "HTTPS from the internet"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_ingress_rule" "alb_http" {
  security_group_id = aws_security_group.alb.id
  description       = "HTTP from the internet (redirects to HTTPS when a certificate is configured)"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
}

resource "aws_vpc_security_group_ingress_rule" "inference_from_alb" {
  security_group_id            = aws_security_group.inference.id
  description                  = "API traffic from the ALB"
  ip_protocol                  = "tcp"
  from_port                    = 8000
  to_port                      = 8000
  referenced_security_group_id = aws_security_group.alb.id
}

resource "aws_vpc_security_group_ingress_rule" "mlflow_from_inference" {
  security_group_id            = aws_security_group.mlflow.id
  description                  = "Inference loads the approved model via MLflow"
  ip_protocol                  = "tcp"
  from_port                    = 5000
  to_port                      = 5000
  referenced_security_group_id = aws_security_group.inference.id
}

resource "aws_vpc_security_group_ingress_rule" "mlflow_from_training" {
  security_group_id            = aws_security_group.mlflow.id
  description                  = "Training logs runs and metrics"
  ip_protocol                  = "tcp"
  from_port                    = 5000
  to_port                      = 5000
  referenced_security_group_id = aws_security_group.training.id
}

resource "aws_vpc_security_group_ingress_rule" "rds_from_mlflow" {
  security_group_id            = aws_security_group.rds.id
  description                  = "PostgreSQL from MLflow only"
  ip_protocol                  = "tcp"
  from_port                    = 5432
  to_port                      = 5432
  referenced_security_group_id = aws_security_group.mlflow.id
}

resource "aws_vpc_security_group_ingress_rule" "endpoints_from_vpc" {
  security_group_id = aws_security_group.endpoints.id
  description       = "HTTPS to VPC endpoints from inside the VPC"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = var.vpc_cidr
}

# --- Egress ----------------------------------------------------------------
# ALB -> targets only. The RDS and endpoint groups never initiate connections.
resource "aws_vpc_security_group_egress_rule" "alb_to_inference" {
  security_group_id            = aws_security_group.alb.id
  description                  = "Forward to inference tasks"
  ip_protocol                  = "tcp"
  from_port                    = 8000
  to_port                      = 8000
  referenced_security_group_id = aws_security_group.inference.id
}

# Tasks need outbound access for the NAT path (ghcr.io image, PyPI, AMP remote write)
# and the VPC endpoints.
resource "aws_vpc_security_group_egress_rule" "tasks_all" {
  for_each = {
    inference = aws_security_group.inference.id
    mlflow    = aws_security_group.mlflow.id
    training  = aws_security_group.training.id
  }

  security_group_id = each.value
  description       = "Outbound via NAT and VPC endpoints"
  ip_protocol       = "-1"
  cidr_ipv4         = "0.0.0.0/0"
}
