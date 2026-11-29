terraform {
  # 1.10+ for native S3 state locking (use_lockfile) and ephemeral resources;
  # 1.11+ for write-only arguments (secret_string_wo in app_secrets.tf).
  required_version = ">= 1.11.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    helm = {
      source  = "hashicorp/helm"
      version = "~> 3.0"
    }
    # Generates the app passwords and keys (app_secrets.tf). 3.7+ is needed
    # for the ephemeral random_password, which never lands in the state file.
    random = {
      source  = "hashicorp/random"
      version = "~> 3.7"
    }
  }

  # Same bucket as the bootstrap stack, its own file (key) inside it.
  backend "s3" {
    bucket       = "librechat-eks-tfstate-739275448192"
    key          = "envs/dev/terraform.tfstate"
    region       = "ap-south-1"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Project     = var.project
      Environment = var.environment
      ManagedBy   = "terraform"
      Stack       = "envs/dev"
    }
  }
}
