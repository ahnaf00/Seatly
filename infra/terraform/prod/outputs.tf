output "raw_bucket" {
  value = module.raw.name
}

output "export_role_arn" {
  value = aws_iam_role.export.arn
}

output "vpc_id" {
  value = aws_vpc.main.id
}

output "subnet_id" {
  value = aws_subnet.public.id
}

output "security_group_id" {
  value = aws_security_group.app.id
}

output "node_role_arn" {
  value = aws_iam_role.node.arn
}
