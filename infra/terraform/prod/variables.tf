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
  description = "IAM user ARN in the assigned AWS account that assumes the export and pipeline roles using MFA."

  validation {
    condition     = can(regex("^arn:aws:iam::[0-9]{12}:user/.+$", var.trainee_principal_arn))
    error_message = "Use the ARN of the assigned IAM user."
  }
}

variable "allowed_ingress_cidrs" {
  type        = list(string)
  nullable    = false
  description = "Approved IPv4 client networks allowed to reach production HTTPS."

  validation {
    condition = length(var.allowed_ingress_cidrs) > 0 && alltrue([
      for c in var.allowed_ingress_cidrs :
      can(cidrhost(c, 0)) && try(cidrnetmask(c) != "0.0.0.0", false)
    ])
    error_message = "Provide at least one approved IPv4 CIDR. A /0 network opens ingress to everyone."
  }
}
