locals {
  https_ingress_cidrs = distinct([for c in var.allowed_ingress_cidrs : cidrsubnet(c, 0, 0)])
}

# The trainee isolation policy denies creating tagged security-group rules. Inline rules are created untagged and authorized against this tagged group.
# Do not split them into aws_vpc_security_group_*_rule or aws_security_group_rule resources.
# Never mix inline rules with separate rule resources for this group.
resource "aws_security_group" "app" {
  name        = "trainee-30248-seatly-sg-app"
  description = "Approved HTTPS clients and outbound software and service access"
  vpc_id      = aws_vpc.main.id
  tags        = { Name = "trainee-30248-seatly-sg-app" }

  ingress {
    description = "HTTPS from an approved client network"
    protocol    = "tcp"
    from_port   = 443
    to_port     = 443
    cidr_blocks = local.https_ingress_cidrs
  }

  egress {
    description = "HTTPS to AWS services, registries and software downloads"
    protocol    = "tcp"
    from_port   = 443
    to_port     = 443
    cidr_blocks = ["0.0.0.0/0"]
  }

  # Ubuntu apt mirrors use HTTP.
  egress {
    description = "HTTP for Ubuntu apt mirrors"
    protocol    = "tcp"
    from_port   = 80
    to_port     = 80
    cidr_blocks = ["0.0.0.0/0"]
  }
}
