terraform {
  required_version = ">= 1.10"

  backend "s3" {
    bucket       = "trainee-30248-seatly-s3-iac-state"
    key          = "prod/terraform.tfstate"
    region       = "ap-southeast-1"
    encrypt      = true
    use_lockfile = true
  }

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.25.0"
    }
  }
}
