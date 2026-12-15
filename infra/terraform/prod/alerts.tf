variable "alert_email" {
  type        = string
  sensitive   = true
  description = "Mailbox that receives Seatly PROD alerts (set in terraform.tfvars, never committed)."

  validation {
    condition     = can(regex("^[^@[:space:]]+@[^@[:space:]]+\\.[^@[:space:]]+$", var.alert_email))
    error_message = "Enter a valid email address for PROD alerts."
  }
}

locals {
  alerts_topic = "trainee-30248-seatly-sns-alerts"
  alerts_user  = "trainee-30248-seatly-user-alerts"
}

resource "aws_sns_topic" "alerts" {
  # CloudWatch alarms cannot publish to a topic encrypted with the AWS-managed SNS key.
  name = local.alerts_topic
  tags = { Name = local.alerts_topic }
}

resource "aws_sns_topic_subscription" "alerts_email" {
  topic_arn = aws_sns_topic.alerts.arn
  protocol  = "email"
  endpoint  = var.alert_email
}

# A scheduled stop sends no data and must not alarm.
resource "aws_cloudwatch_metric_alarm" "cpu_high" {
  alarm_name          = "trainee-30248-seatly-alarm-cpu-high"
  alarm_description   = "PROD node CPU at or above 80 % for 10 minutes."
  namespace           = "AWS/EC2"
  metric_name         = "CPUUtilization"
  dimensions          = { InstanceId = aws_instance.app.id }
  statistic           = "Average"
  period              = 300
  evaluation_periods  = 2
  threshold           = 80
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "missing"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]
  tags                = { Name = "trainee-30248-seatly-alarm-cpu-high" }
}

resource "aws_cloudwatch_metric_alarm" "status_recover" {
  alarm_name          = "trainee-30248-seatly-alarm-status-recover"
  alarm_description   = "PROD node failed the AWS system status check for 2 minutes; EC2 recovers the instance."
  namespace           = "AWS/EC2"
  metric_name         = "StatusCheckFailed_System"
  dimensions          = { InstanceId = aws_instance.app.id }
  statistic           = "Maximum"
  period              = 60
  evaluation_periods  = 2
  threshold           = 1
  comparison_operator = "GreaterThanOrEqualToThreshold"
  treat_missing_data  = "missing"
  alarm_actions       = ["arn:aws:automate:${var.region}:ec2:recover", aws_sns_topic.alerts.arn]
  ok_actions          = [aws_sns_topic.alerts.arn]
  tags                = { Name = "trainee-30248-seatly-alarm-status-recover" }
}

resource "aws_cloudwatch_metric_alarm" "cpu_credits" {
  alarm_name          = "trainee-30248-seatly-alarm-cpu-credits"
  alarm_description   = "PROD node is being charged for surplus CPU credits."
  namespace           = "AWS/EC2"
  metric_name         = "CPUSurplusCreditsCharged"
  dimensions          = { InstanceId = aws_instance.app.id }
  statistic           = "Maximum"
  period              = 300
  evaluation_periods  = 1
  threshold           = 0
  comparison_operator = "GreaterThanThreshold"
  treat_missing_data  = "missing"
  alarm_actions       = [aws_sns_topic.alerts.arn]
  tags                = { Name = "trainee-30248-seatly-alarm-cpu-credits" }
}

# Create this user's access key outside Terraform so it never enters the state file.
resource "aws_iam_user" "alerts" {
  name                 = local.alerts_user
  permissions_boundary = local.boundary_arn
  tags                 = { Name = local.alerts_user }

  lifecycle {
    # Preserve access key description tags added by the AWS console.
    ignore_changes = [tags]
  }
}

resource "aws_iam_user_policy" "alerts" {
  name = local.alerts_user
  user = aws_iam_user.alerts.name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect   = "Allow"
      Action   = "sns:Publish"
      Resource = aws_sns_topic.alerts.arn
    }]
  })
}
