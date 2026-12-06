data "aws_caller_identity" "current" {}

locals {
  bucket_name     = "trainee-30248-seatly-s3-data-raw"
  export_role     = "trainee-30248-seatly-iam-export"
  account_id      = data.aws_caller_identity.current.account_id
  boundary_arn    = "arn:aws:iam::${local.account_id}:policy/BJIT-ACADEMY-YSD6-DEVOPS-CLOUD-TRAINEES-BOUNDARY"
  token_parameter = "arn:aws:ssm:${var.region}:${local.account_id}:parameter/trainee-30248/seatly/databricks-token"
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

module "raw" {
  source      = "../modules/protected-bucket"
  bucket_name = local.bucket_name
}

resource "aws_iam_role" "export" {
  name                 = local.export_role
  permissions_boundary = local.boundary_arn
  tags                 = { Name = local.export_role }

  lifecycle {
    precondition {
      condition     = split(":", var.trainee_principal_arn)[4] == local.account_id
      error_message = "The trainee IAM user must be in the assigned AWS account."
    }
  }

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { AWS = var.trainee_principal_arn }
      Condition = { Bool = { "aws:MultiFactorAuthPresent" = "true" } }
    }]
  })
}

resource "aws_iam_role_policy" "export" {
  name = "trainee-30248-seatly-iam-export-orders"
  role = aws_iam_role.export.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ReadOrders"
        Effect   = "Allow"
        Action   = "s3:GetObject"
        Resource = "${module.raw.arn}/orders/*"
      },
      {
        Sid       = "WriteNewOrders"
        Effect    = "Allow"
        Action    = "s3:PutObject"
        Resource  = "${module.raw.arn}/orders/*"
        Condition = { StringEquals = { "s3:if-none-match" = "*" } }
      },
      {
        Sid       = "ListOrders"
        Effect    = "Allow"
        Action    = "s3:ListBucket"
        Resource  = module.raw.arn
        Condition = { StringLike = { "s3:prefix" = "orders/*" } }
      },
      {
        Sid      = "ReadDatabricksToken"
        Effect   = "Allow"
        Action   = "ssm:GetParameter"
        Resource = local.token_parameter
      },
      {
        Sid      = "DecryptDatabricksTokenThroughSSM"
        Effect   = "Allow"
        Action   = "kms:Decrypt"
        Resource = "arn:aws:kms:${var.region}:${local.account_id}:key/*"
        Condition = {
          StringEquals = {
            "kms:ViaService"                      = "ssm.${var.region}.amazonaws.com"
            "kms:EncryptionContext:PARAMETER_ARN" = local.token_parameter
          }
          "ForAnyValue:StringEquals" = { "kms:ResourceAliases" = "alias/aws/ssm" }
        }
      }
    ]
  })
}
