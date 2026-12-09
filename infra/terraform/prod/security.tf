resource "aws_security_group" "app" {
  name        = "trainee-30248-seatly-sg-app"
  description = "Approved HTTPS clients and outbound software and service access"
  vpc_id      = aws_vpc.main.id
  tags        = { Name = "trainee-30248-seatly-sg-app" }
}

locals {
  https_ingress_cidrs = distinct([for c in var.allowed_ingress_cidrs : cidrsubnet(c, 0, 0)])
}

resource "aws_vpc_security_group_ingress_rule" "https" {
  for_each = { for i, cidr in local.https_ingress_cidrs : cidr => i + 1 }

  security_group_id = aws_security_group.app.id
  description       = "HTTPS from an approved client network"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = each.key
  tags              = { Name = format("trainee-30248-seatly-sgr-https-in-%02d", each.value) }
}

resource "aws_vpc_security_group_egress_rule" "https" {
  security_group_id = aws_security_group.app.id
  description       = "HTTPS to AWS services, registries and software downloads"
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = "0.0.0.0/0"
  tags              = { Name = "trainee-30248-seatly-sgr-https-out" }
}

# Ubuntu apt mirrors use HTTP.
resource "aws_vpc_security_group_egress_rule" "http" {
  security_group_id = aws_security_group.app.id
  description       = "HTTP for Ubuntu apt mirrors"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
  cidr_ipv4         = "0.0.0.0/0"
  tags              = { Name = "trainee-30248-seatly-sgr-http-out" }
}
