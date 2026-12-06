locals {
  bucket_name = "trainee-30248-seatly-s3-iac-state"
}

provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Name        = local.bucket_name
      Owner       = "trainee-30248"
      Project     = "seatly"
      Environment = "prod"
      CostCenter  = "bjit-academy-ysd6-devops-cloud-final-project"
    }
  }
}

module "state" {
  source      = "../modules/protected-bucket"
  bucket_name = local.bucket_name
}
