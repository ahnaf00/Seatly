variable "region" {
  type    = string
  default = "ap-southeast-1"

  validation {
    condition     = var.region == "ap-southeast-1"
    error_message = "Seatly resources must be in ap-southeast-1."
  }
}

variable "trainee_principal_arn" {
  type        = string
  description = "IAM user ARN in the assigned AWS account that assumes the export role using MFA."

  validation {
    condition     = can(regex("^arn:aws:iam::[0-9]{12}:user/.+$", var.trainee_principal_arn))
    error_message = "Use the ARN of the assigned IAM user."
  }
}
