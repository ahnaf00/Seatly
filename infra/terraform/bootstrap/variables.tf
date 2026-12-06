variable "region" {
  type    = string
  default = "ap-southeast-1"

  validation {
    condition     = var.region == "ap-southeast-1"
    error_message = "Seatly resources must be in ap-southeast-1."
  }
}
