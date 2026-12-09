terraform {
  required_version = ">= 1.11"

  backend "s3" {
    bucket       = "trainee-30248-seatly-s3-iac-state"
    key          = "prod/terraform.tfstate"
    region       = "ap-southeast-1"
    encrypt      = true
    use_lockfile = true
  }

  required_providers {
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.8.1"
    }
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.25.0"
    }
  }
}
