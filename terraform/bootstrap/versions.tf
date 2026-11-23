terraform {
  # 1.10+ is needed for native S3 state locking (use_lockfile), so no DynamoDB table.
  required_version = ">= 1.10.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }

  # The first apply on a fresh account runs with local state (comment this
  # block out). Once the state bucket exists, run `terraform init -migrate-state`.
  # See docs/runbooks/00-account-setup.md.
  backend "s3" {
    bucket       = "librechat-eks-tfstate-739275448192"
    key          = "bootstrap/terraform.tfstate"
    region       = "ap-south-1"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project   = var.project
      ManagedBy = "terraform"
      Stack     = "bootstrap"
    }
  }
}
