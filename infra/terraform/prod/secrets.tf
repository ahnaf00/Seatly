locals {
  app_secret_keys = [
    "POSTGRES_PASSWORD",
    "EVENTS_DB_PASSWORD",
    "BOOKINGS_DB_PASSWORD",
    "PAYMENTS_DB_PASSWORD",
    "EXPORT_DB_PASSWORD",
    "EVENT_SERVICE_APP_KEY",
    "BOOKINGS_APP_KEY",
    "ADMIN_API_TOKEN",
    "REDIS_BOOKING_PRODUCER_PASSWORD",
    "REDIS_TICKET_WORKER_PASSWORD",
    "TICKET_HMAC_KEY",
  ]
}

variable "app_secrets" {
  type      = map(string)
  sensitive = true
  ephemeral = true
  nullable  = false

  validation {
    condition = toset(keys(var.app_secrets)) == toset(local.app_secret_keys) && alltrue([
      for value in values(var.app_secrets) : try(trimspace(value) != "", false)
    ])
    error_message = "Supply exactly the eleven application keys in secrets.tfvars.example with a non-empty value for each."
  }
}

variable "databricks_token" {
  type      = string
  sensitive = true
  ephemeral = true
  nullable  = false

  validation {
    condition     = trimspace(var.databricks_token) != ""
    error_message = "Supply the current Databricks workspace token."
  }
}

variable "secrets_version" {
  type        = number
  default     = 1
  nullable    = false
  description = "Increment to write the supplied application secrets and Databricks token."

  validation {
    condition     = var.secrets_version >= 1 && floor(var.secrets_version) == var.secrets_version
    error_message = "Use a positive integer for the secrets version."
  }
}

resource "aws_ssm_parameter" "app" {
  for_each = toset(local.app_secret_keys)

  name             = "/trainee-30248/seatly/prod/${each.key}"
  type             = "SecureString"
  tier             = "Standard"
  value_wo         = var.app_secrets[each.key]
  value_wo_version = var.secrets_version
  tags             = { Name = "trainee-30248-seatly-param-${replace(lower(each.key), "_", "-")}" }
}

resource "aws_ssm_parameter" "databricks_token" {
  name             = "/trainee-30248/seatly/databricks-token"
  type             = "SecureString"
  tier             = "Standard"
  value_wo         = var.databricks_token
  value_wo_version = var.secrets_version
  tags             = { Name = "trainee-30248-seatly-param-databricks-token" }
}
