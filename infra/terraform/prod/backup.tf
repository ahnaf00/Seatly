locals {
  backup_bucket = "trainee-30248-seatly-s3-backup"
  backup_role   = "trainee-30248-seatly-role-backup"
}

module "backup" {
  source      = "../modules/protected-bucket"
  bucket_name = local.backup_bucket
  tags        = { Name = local.backup_bucket }
}

# The node's host timer assumes this role to upload the daily dump. Pods never hold AWS credentials.
resource "aws_iam_role" "backup" {
  name                 = local.backup_role
  permissions_boundary = local.boundary_arn
  tags                 = { Name = local.backup_role }

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { AWS = aws_iam_role.node.arn }
    }]
  })
}

resource "aws_iam_role_policy" "backup" {
  name = local.backup_role
  role = aws_iam_role.backup.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "PutDailyBackups"
      Effect   = "Allow"
      Action   = "s3:PutObject"
      Resource = "${module.backup.arn}/daily/*"
    }]
  })
}
