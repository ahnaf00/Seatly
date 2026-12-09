data "aws_caller_identity" "current" {}

locals {
  bucket_name     = "trainee-30248-seatly-s3-data-raw"
  export_role     = "trainee-30248-seatly-role-export"
  account_id      = data.aws_caller_identity.current.account_id
  boundary_arn    = "arn:aws:iam::${local.account_id}:policy/BJIT-ACADEMY-YSD6-DEVOPS-CLOUD-TRAINEES-BOUNDARY"
  token_parameter = aws_ssm_parameter.databricks_token.arn

  common_tags = {
    Owner       = "trainee-30248"
    Project     = "seatly"
    Environment = "prod"
    CostCenter  = "bjit-academy-ysd6-devops-cloud-final-project"
  }
}

provider "aws" {
  region = var.region

  default_tags {
    tags = merge({ Name = local.bucket_name }, local.common_tags)
  }
}

module "raw" {
  source      = "../modules/protected-bucket"
  bucket_name = local.bucket_name
}
