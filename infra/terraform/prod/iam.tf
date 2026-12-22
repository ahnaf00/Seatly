locals {
  node_role          = "trainee-30248-seatly-role-node"
  pipeline_role      = "trainee-30248-seatly-role-pipeline"
  ci_user            = "trainee-30248-seatly-user-ci"
  prod_parameter_arn = "arn:aws:ssm:${var.region}:${local.account_id}:parameter/trainee-30248/seatly/prod/*"
  services           = ["event-service", "booking-service", "payment-service", "ticket-worker", "seatly-web"]

  trainee_mfa_trust = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { AWS = var.trainee_principal_arn }
      Condition = { Bool = { "aws:MultiFactorAuthPresent" = "true" } }
    }]
  })
}

resource "aws_cloudwatch_log_group" "app" {
  name              = "/trainee-30248/seatly/prod/app"
  retention_in_days = 7
  tags              = { Name = "trainee-30248-seatly-log-app" }
}

resource "aws_iam_role" "node" {
  name                 = local.node_role
  permissions_boundary = local.boundary_arn
  tags                 = { Name = local.node_role }

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "ec2.amazonaws.com" }
    }]
  })
}

resource "aws_iam_instance_profile" "node" {
  name = "trainee-30248-seatly-profile-node"
  role = aws_iam_role.node.name
  tags = { Name = "trainee-30248-seatly-profile-node" }
}

resource "aws_iam_role_policy_attachment" "session_manager" {
  role       = aws_iam_role.node.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"

  # Install the parameter-read restriction before attaching the managed policy.
  depends_on = [aws_iam_role_policy.node]
}

resource "aws_iam_role_policy" "node" {
  name = local.node_role
  role = aws_iam_role.node.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "PullSeatlyImages"
        Effect   = "Allow"
        Action   = ["ecr:BatchGetImage", "ecr:GetDownloadUrlForLayer", "ecr:BatchCheckLayerAvailability"]
        Resource = [for repo in aws_ecr_repository.app : repo.arn]
      },
      {
        # AWS does not support repository scoping for GetAuthorizationToken.
        Effect   = "Allow"
        Action   = "ecr:GetAuthorizationToken"
        Resource = "*"
      },
      {
        Effect   = "Allow"
        Action   = ["ssm:GetParameter", "ssm:GetParametersByPath"]
        Resource = local.prod_parameter_arn
      },
      {
        # The Session Manager managed policy grants both read actions on all parameters.
        Sid         = "LimitManagedPolicyParameterReads"
        Effect      = "Deny"
        Action      = ["ssm:GetParameter", "ssm:GetParameters"]
        NotResource = local.prod_parameter_arn
      },
      {
        Effect   = "Allow"
        Action   = "kms:Decrypt"
        Resource = "arn:aws:kms:${var.region}:${local.account_id}:key/*"
        Condition = {
          StringEquals               = { "kms:ViaService" = "ssm.${var.region}.amazonaws.com" }
          StringLike                 = { "kms:EncryptionContext:PARAMETER_ARN" = local.prod_parameter_arn }
          "ForAnyValue:StringEquals" = { "kms:ResourceAliases" = "alias/aws/ssm" }
        }
      },
      {
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents", "logs:DescribeLogStreams"]
        Resource = [aws_cloudwatch_log_group.app.arn, "${aws_cloudwatch_log_group.app.arn}:*"]
      },
      {
        Sid      = "AssumeBackupRole"
        Effect   = "Allow"
        Action   = "sts:AssumeRole"
        Resource = aws_iam_role.backup.arn
      },
      {
        Sid      = "AssumeExportRole"
        Effect   = "Allow"
        Action   = "sts:AssumeRole"
        Resource = aws_iam_role.export.arn
      }
    ]
  })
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

  assume_role_policy = jsonencode(merge(jsondecode(local.trainee_mfa_trust), {
    Statement = concat(jsondecode(local.trainee_mfa_trust).Statement, [{
      Sid       = "TrustNode"
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { AWS = aws_iam_role.node.arn }
    }])
  }))
}

resource "aws_iam_role" "pipeline" {
  name                 = local.pipeline_role
  permissions_boundary = local.boundary_arn
  assume_role_policy   = local.trainee_mfa_trust
  tags                 = { Name = local.pipeline_role }

  lifecycle {
    precondition {
      condition     = split(":", var.trainee_principal_arn)[4] == local.account_id
      error_message = "The trainee IAM user must be in the assigned AWS account."
    }
  }
}

resource "aws_iam_role_policy" "pipeline" {
  name = local.pipeline_role
  role = aws_iam_role.pipeline.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        # ECR authorization tokens cannot be scoped to a repository.
        Effect   = "Allow"
        Action   = "ecr:GetAuthorizationToken"
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability", "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart", "ecr:CompleteLayerUpload", "ecr:PutImage",
          "ecr:BatchGetImage", "ecr:DescribeImages",
        ]
        Resource = [for name in sort(local.services) : aws_ecr_repository.app[name].arn]
      },
    ]
  })
}

resource "aws_iam_user" "ci" {
  name                 = local.ci_user
  permissions_boundary = local.boundary_arn
  tags                 = { Name = local.ci_user }

  lifecycle {
    # The AWS console tags the user with each access key's description; keep those tags.
    ignore_changes = [tags]
  }
}

resource "aws_iam_user_policy" "ci" {
  name = local.ci_user
  user = aws_iam_user.ci.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        # ECR authorization tokens cannot be scoped to a repository.
        Effect   = "Allow"
        Action   = "ecr:GetAuthorizationToken"
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability", "ecr:InitiateLayerUpload",
          "ecr:UploadLayerPart", "ecr:CompleteLayerUpload", "ecr:PutImage",
          "ecr:BatchGetImage", "ecr:DescribeImages",
        ]
        Resource = [for name in sort(local.services) : aws_ecr_repository.app[name].arn]
      },
      {
        Effect   = "Allow"
        Action   = "ssm:SendCommand"
        Resource = [aws_instance.app.arn, "arn:aws:ssm:${var.region}::document/AWS-RunShellScript"]
      },
      {
        # These actions do not support resource scoping.
        Effect   = "Allow"
        Action   = ["ssm:GetCommandInvocation", "sts:GetCallerIdentity", "ec2:DescribeInstances"]
        Resource = "*"
      },
    ]
  })
}

resource "aws_iam_role_policy" "export" {
  name = "trainee-30248-seatly-role-export-orders"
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
