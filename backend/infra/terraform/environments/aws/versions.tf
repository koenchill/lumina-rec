terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.81"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }

  # Remote state is strongly recommended for anything shared. Example (create the
  # bucket and lock table first, then uncomment):
  #
  # backend "s3" {
  #   bucket         = "<your-tfstate-bucket>"
  #   key            = "lumina-rec/aws/terraform.tfstate"
  #   region         = "us-east-1"
  #   dynamodb_table = "<your-lock-table>"
  #   encrypt        = true
  # }
}
