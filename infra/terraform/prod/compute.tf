locals {
  instance_name = "trainee-30248-seatly-ec2-app-01"
  volume_name   = "trainee-30248-seatly-ebs-app-01"

  # The PROD monitoring overlay and its base, written to the node at first boot.
  monitoring_k8s = "${path.module}/../../../ops/monitoring/kubernetes"
  monitoring_manifests = setunion(
    fileset(local.monitoring_k8s, "base/*.yaml"),
    fileset(local.monitoring_k8s, "overlays/prod/*.yaml"),
  )
}

data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }
}

resource "aws_launch_template" "app" {
  name                   = "trainee-30248-seatly-lt-app"
  image_id               = data.aws_ami.ubuntu.id
  instance_type          = "t3a.medium"
  update_default_version = true
  tags                   = { Name = "trainee-30248-seatly-lt-app" }

  iam_instance_profile {
    name = aws_iam_instance_profile.node.name
  }

  # IMDSv2 only; the hop limit keeps node credentials out of ordinary networked pods.
  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  block_device_mappings {
    device_name = data.aws_ami.ubuntu.root_device_name

    ebs {
      volume_type           = "gp3"
      volume_size           = 30
      encrypted             = true
      delete_on_termination = true
    }
  }

  network_interfaces {
    device_index                = 0
    subnet_id                   = aws_subnet.public.id
    security_groups             = [aws_security_group.app.id]
    associate_public_ip_address = true
    delete_on_termination       = true
  }

  # Provider default tags do not propagate to resources created by a launch template.
  tag_specifications {
    resource_type = "instance"
    tags          = merge(local.common_tags, { Name = local.instance_name })
  }

  tag_specifications {
    resource_type = "volume"
    tags          = merge(local.common_tags, { Name = local.volume_name })
  }

  tag_specifications {
    resource_type = "network-interface"
    tags          = merge(local.common_tags, { Name = "trainee-30248-seatly-eni-app-01" })
  }

  # Gzip keeps the user data under the 16 KB AWS limit; cloud-init unpacks it.
  user_data = base64gzip(templatefile("${path.module}/bootstrap/node.sh.tftpl", {
    # Match the version pinned in infra/vagrant/Vagrantfile.
    k3s_version        = "v1.37.3+k3s1"
    k3s_install_sha256 = "ed01f89fd977bf20ac1516bbebf8370bf3ddbaa55dac8aba610956a4c78cc00b" # SHA-256 of the official install.sh at that tag; change it together with k3s_version.
    traefik_config     = chomp(file("${path.module}/../../../deploy/kubernetes/overlays/dev/traefik-config.yaml"))
    secrets_sync       = file("${path.module}/bootstrap/seatly-secrets-sync.sh")
    deployer_rbac      = chomp(file("${path.module}/bootstrap/seatly-deployer.yaml"))
    export_node_files = { for name in ["seatly-export-run", "seatly-export.service", "seatly-export.timer", "export.env.example"] :
      name => file("${path.module}/../../../ops/node/${name}")
    }
    export_modules = { for name in ["batch", "commit_watermark", "dispatch", "host_dispatch", "upload"] :
      name => file("${path.module}/../../../data/export/${name}.py")
    }
    backup_script    = file("${path.module}/../../../ops/recovery/backup.sh")
    backup_bucket    = local.backup_bucket
    backup_role_arn  = aws_iam_role.backup.arn
    cloudwatch_agent = file("${path.module}/bootstrap/cloudwatch-agent.sh")
    monitoring_yaml  = { for f in local.monitoring_manifests : f => chomp(file("${local.monitoring_k8s}/${f}")) }
    db_monitor       = file("${local.monitoring_k8s}/create-db-monitor.sh")
  }))

  lifecycle {
    # A newer Ubuntu image must not rebuild the server.
    ignore_changes = [image_id]
  }
}

resource "aws_instance" "app" {
  monitoring                           = false
  instance_initiated_shutdown_behavior = "stop"
  tags                                 = { Name = local.instance_name }
  # The isolation policy requires Owner on the root volume at launch, and provider default tags may not reach volume_tags.
  volume_tags = merge(local.common_tags, { Name = local.volume_name })

  launch_template {
    id      = aws_launch_template.app.id
    version = aws_launch_template.app.latest_version
  }

  lifecycle {
    # Template edits take effect when the operator deliberately rebuilds the server.
    # User data comes only from the launch template; without this the provider reads it back as drift and stops the instance to clear it.
    ignore_changes = [launch_template, user_data, user_data_base64]
  }

  # First boot downloads K3s and registers with Session Manager.
  depends_on = [
    aws_route_table_association.public,
    aws_security_group.app,
    aws_iam_role_policy_attachment.session_manager,
  ]
}
