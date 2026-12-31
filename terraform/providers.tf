terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.80"
    }
  }

  # Remote state stored in S3 with native S3 lockfile (use_lockfile = true, Terraform >= 1.10).
  # No DynamoDB table needed! The bootstrap S3 bucket name is passed at `terraform init` time
  # via backend config (or kept in a gitignored backend.hcl) so no account-specific IDs leak.
  backend "s3" {
    key          = "kubepilot-ai/terraform.tfstate"
    region       = "ap-south-1"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project   = var.project_name
      ManagedBy = "terraform"
      Env       = var.environment
    }
  }
}
