output "raw_bucket" {
  value = module.raw.name
}

output "export_role_arn" {
  value = aws_iam_role.export.arn
}
