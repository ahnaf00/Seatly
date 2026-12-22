resource "aws_ecr_repository" "app" {
  for_each = setunion(toset(local.services), ["export"])

  name                 = "trainee-30248-seatly-ecr-${each.key}"
  image_tag_mutability = "IMMUTABLE"
  force_delete         = false
  tags                 = { Name = "trainee-30248-seatly-ecr-${each.key}" }

  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }
}

resource "aws_ecr_lifecycle_policy" "app" {
  for_each = aws_ecr_repository.app

  repository = each.value.name
  policy = jsonencode({
    rules = [{
      rulePriority = 1
      description  = "Keep the ten newest images for rollback"
      selection = {
        tagStatus   = "any"
        countType   = "imageCountMoreThan"
        countNumber = 10
      }
      action = { type = "expire" }
    }]
  })
}
