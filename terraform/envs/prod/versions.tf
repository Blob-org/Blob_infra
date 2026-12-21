terraform {
  required_version = ">= 1.10"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.75"
    }
  }

  # Partial configuration: the state bucket comes from backend.hcl
  # (copy backend.hcl.example). use_lockfile locks state with an S3 object,
  # so no DynamoDB table is needed.
  backend "s3" {
    key          = "prod/terraform.tfstate"
    encrypt      = true
    use_lockfile = true
  }
}

provider "aws" {
  region              = var.region
  allowed_account_ids = [var.account_id]

  default_tags {
    tags = {
      Project     = "blob"
      Environment = "prod"
      ManagedBy   = "terraform"
      Repository  = "Blob-org/Blob_infra"
    }
  }
}
