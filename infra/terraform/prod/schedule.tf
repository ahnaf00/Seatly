variable "start_hour_dhaka" {
  type        = number
  default     = 9
  nullable    = false
  description = "Start of the working day in Dhaka, in whole hours."

  validation {
    condition     = var.start_hour_dhaka >= 6 && var.start_hour_dhaka <= 23 && floor(var.start_hour_dhaka) == var.start_hour_dhaka
    error_message = "Use a whole hour from 6 to 23 so the UTC rule runs on the same weekday."
  }
}

variable "stop_hour_dhaka" {
  type        = number
  default     = 18
  nullable    = false
  description = "End of the working day in Dhaka, in whole hours."

  validation {
    condition     = var.stop_hour_dhaka > var.start_hour_dhaka && var.stop_hour_dhaka <= 23 && floor(var.stop_hour_dhaka) == var.stop_hour_dhaka
    error_message = "Use a whole hour after the start hour and before midnight."
  }
}

variable "holidays" {
  type        = list(string)
  default     = ["2026-12-16", "2026-12-25"]
  nullable    = false
  description = "Dhaka dates on which the node skips its scheduled start."

  validation {
    condition = alltrue([for date in var.holidays :
      can(regex("^[0-9]{4}-[0-9]{2}-[0-9]{2}$", date)) && can(formatdate("YYYY-MM-DD", "${date}T00:00:00Z"))
    ])
    error_message = "Use calendar dates in YYYY-MM-DD format."
  }
}

locals {
  power_role     = "trainee-30248-seatly-role-power"
  power_function = "trainee-30248-seatly-lambda-power"

  # EventBridge rules use UTC. Dhaka is UTC+6 all year with no daylight saving.
  utc_offset_hours = 6
  power_hours_utc = {
    start = var.start_hour_dhaka - local.utc_offset_hours
    stop  = var.stop_hour_dhaka - local.utc_offset_hours
  }
}

resource "aws_cloudwatch_log_group" "power" {
  name              = "/trainee-30248/seatly/prod/power"
  retention_in_days = 7
  tags              = { Name = "trainee-30248-seatly-log-power" }
}

resource "aws_iam_role" "power" {
  name                 = local.power_role
  permissions_boundary = local.boundary_arn
  tags                 = { Name = local.power_role }

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Action    = "sts:AssumeRole"
      Principal = { Service = "lambda.amazonaws.com" }
    }]
  })
}

resource "aws_iam_role_policy" "power" {
  name = local.power_role
  role = aws_iam_role.power.name
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect   = "Allow"
        Action   = ["ec2:StartInstances", "ec2:StopInstances"]
        Resource = aws_instance.app.arn
      },
      {
        Effect   = "Allow"
        Action   = ["logs:CreateLogStream", "logs:PutLogEvents"]
        Resource = "${aws_cloudwatch_log_group.power.arn}:log-stream:*"
      },
    ]
  })
}

data "archive_file" "power" {
  type             = "zip"
  source_file      = "${path.module}/lambda/power.py"
  output_path      = "${path.module}/.terraform/power.zip"
  output_file_mode = "0644"
}

resource "aws_lambda_function" "power" {
  function_name    = local.power_function
  role             = aws_iam_role.power.arn
  runtime          = "python3.13"
  handler          = "power.handler"
  filename         = data.archive_file.power.output_path
  source_code_hash = data.archive_file.power.output_base64sha256
  timeout          = 30
  memory_size      = 128
  tags             = { Name = local.power_function }

  environment {
    variables = {
      INSTANCE_ID      = aws_instance.app.id
      HOLIDAYS         = jsonencode(var.holidays)
      UTC_OFFSET_HOURS = tostring(local.utc_offset_hours)
    }
  }

  logging_config {
    log_format = "Text"
    log_group  = aws_cloudwatch_log_group.power.name
  }

  depends_on = [aws_iam_role_policy.power]
}

resource "aws_cloudwatch_event_rule" "power" {
  for_each = local.power_hours_utc

  name                = "trainee-30248-seatly-rule-${each.key}-app"
  schedule_expression = "cron(0 ${each.value} ? * MON-FRI *)"
  state               = "ENABLED"
  tags                = { Name = "trainee-30248-seatly-rule-${each.key}-app" }
}

resource "aws_lambda_permission" "power" {
  for_each = aws_cloudwatch_event_rule.power

  statement_id  = each.value.name
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.power.function_name
  principal     = "events.amazonaws.com"
  source_arn    = each.value.arn
}

resource "aws_cloudwatch_event_target" "power" {
  for_each = aws_cloudwatch_event_rule.power

  rule      = each.value.name
  target_id = local.power_function
  arn       = aws_lambda_function.power.arn
  input     = jsonencode({ action = each.key })

  depends_on = [aws_lambda_permission.power]
}
