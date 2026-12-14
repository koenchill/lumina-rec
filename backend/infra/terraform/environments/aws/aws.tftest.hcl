# Offline plan tests (no AWS credentials, no cost): `terraform test` from this directory.
# Providers are mocked, so these check Terraform logic (counts, conditions, wiring),
# not real AWS behaviour.

mock_provider "aws" {
  mock_data "aws_availability_zones" {
    defaults = {
      names = ["us-east-1a", "us-east-1b", "us-east-1c"]
    }
  }

  mock_data "aws_caller_identity" {
    defaults = {
      account_id = "123456789012"
    }
  }

  mock_data "aws_partition" {
    defaults = {
      partition = "aws"
    }
  }

  # Policy documents must be valid JSON for the resources that embed them.
  mock_data "aws_iam_policy_document" {
    defaults = {
      json = "{\"Version\":\"2012-10-17\",\"Statement\":[]}"
    }
  }
}

mock_provider "random" {}

run "bootstrap_runs_no_inference_tasks" {
  command = plan

  assert {
    condition     = aws_ecs_service.inference.desired_count == 0
    error_message = "Bootstrap (inference_enabled=false) must not start inference tasks."
  }

  assert {
    condition     = aws_appautoscaling_target.inference.max_capacity == 0
    error_message = "Auto scaling must not scale a disabled service up."
  }

  assert {
    condition     = length(aws_lb_listener.https) == 0
    error_message = "Without a domain or certificate the ALB serves HTTP only."
  }

  assert {
    condition     = length(aws_vpc_endpoint.interface) == 4
    error_message = "Interface endpoints are on by default."
  }
}

run "enabled_with_domain_gets_https_and_scales" {
  command = plan

  variables {
    inference_enabled   = true
    inference_image_tag = "abc123"
    model_run_id        = "run-1"
    model_sha256        = "deadbeef"
    domain_name         = "api.example.com"
    route53_zone_id     = "Z0123456789ABC"
  }

  assert {
    condition     = aws_ecs_service.inference.desired_count == 2
    error_message = "Enabled service starts at inference_min_count."
  }

  assert {
    condition     = length(aws_lb_listener.https) == 1 && length(aws_acm_certificate.main) == 1
    error_message = "A domain with a hosted zone issues a certificate and enables HTTPS."
  }

  assert {
    condition     = length(aws_route53_record.api) == 1
    error_message = "A domain with a hosted zone gets a DNS alias record."
  }
}

run "enabled_without_model_pin_is_rejected" {
  command = plan

  variables {
    inference_enabled   = true
    inference_image_tag = "abc123"
    # model_run_id and model_sha256 intentionally missing
  }

  expect_failures = [aws_ecs_service.inference]
}

run "cost_lean_variant" {
  command = plan

  variables {
    enable_interface_endpoints = false
    enable_prometheus          = false
    db_multi_az                = false
  }

  assert {
    condition     = length(aws_vpc_endpoint.interface) == 0 && length(aws_prometheus_workspace.main) == 0
    error_message = "Cost levers must remove interface endpoints and the Prometheus workspace."
  }

  assert {
    condition     = aws_db_instance.mlflow.multi_az == false
    error_message = "db_multi_az=false must disable the standby."
  }
}
