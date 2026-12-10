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

output "instance_id" {
  value = aws_instance.app.id
}

output "public_ip" {
  description = "Public IPv4 address at the last state refresh. It changes after a stop and start."
  value       = aws_instance.app.public_ip
}

output "ecr_repository_urls" {
  value = { for service, repo in aws_ecr_repository.app : service => repo.repository_url }
}

output "pipeline_role_arn" {
  value = aws_iam_role.pipeline.arn
}

output "ci_user_arn" {
  value = aws_iam_user.ci.arn
}

output "backup_bucket" {
  value = module.backup.name
}

output "backup_role_arn" {
  value = aws_iam_role.backup.arn
}
