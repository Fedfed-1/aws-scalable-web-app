data "aws_ssm_parameter" "al2023_ami" {
  name = "/aws/service/ami-amazon-linux-latest/al2023-ami-kernel-default-x86_64"
}

resource "aws_launch_template" "app" {
  name_prefix   = "${local.name}-app-"
  description   = "TaskBoard Node.js application instance"
  image_id      = data.aws_ssm_parameter.al2023_ami.value
  instance_type = var.instance_type

  vpc_security_group_ids = [aws_security_group.app.id]

  iam_instance_profile {
    name = aws_iam_instance_profile.app.name
  }

  metadata_options {
    http_endpoint               = "enabled"
    http_tokens                 = "required"
    http_put_response_hop_limit = 1
  }

  monitoring {
    enabled = true
  }

  block_device_mappings {
    device_name = "/dev/xvda"

    ebs {
      volume_size           = var.root_volume_size
      volume_type           = "gp3"
      encrypted             = true
      delete_on_termination = true
    }
  }

  user_data = base64encode(templatefile("${path.module}/user_data/app-bootstrap.sh.tftpl", {
    aws_region              = var.aws_region
    ssm_prefix              = local.ssm_prefix
    app_port                = local.app_port
    artifact_bucket         = aws_s3_bucket.artifacts.id
    artifact_key            = local.app_artifact_key
    app_version             = local.app_version
    log_group_name          = local.app_log_group_name
    cloudwatch_config_param = "${local.ssm_prefix}/cloudwatch/config"
    environment             = var.environment
  }))

  tag_specifications {
    resource_type = "instance"

    tags = merge(local.common_tags, {
      Name = "${local.name}-app"
      Role = "app"
    })
  }

  tag_specifications {
    resource_type = "volume"

    tags = merge(local.common_tags, {
      Name = "${local.name}-app-volume"
    })
  }

  tags = merge(local.common_tags, { Name = "${local.name}-launch-template" })

  update_default_version = true

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_autoscaling_group" "app" {
  name = "${local.name}-asg"

  vpc_zone_identifier = aws_subnet.private[*].id
  min_size            = var.asg_min_size
  desired_capacity    = var.asg_desired_capacity
  max_size            = var.asg_max_size

  target_group_arns         = [aws_lb_target_group.app.arn]
  health_check_type         = "ELB"
  health_check_grace_period = 300
  default_cooldown          = 300
  termination_policies      = ["Default"]
  wait_for_capacity_timeout = "20m"
  protect_from_scale_in     = false

  launch_template {
    id      = aws_launch_template.app.id
    version = aws_launch_template.app.latest_version
  }

  instance_refresh {
    strategy = "Rolling"

    preferences {
      min_healthy_percentage = 50
      instance_warmup        = 180
      auto_rollback          = true
    }

  }

  enabled_metrics = [
    "GroupDesiredCapacity",
    "GroupInServiceInstances",
    "GroupMaxSize",
    "GroupMinSize",
    "GroupPendingInstances",
    "GroupStandbyInstances",
    "GroupTerminatingInstances",
    "GroupTotalInstances",
  ]

  dynamic "tag" {
    for_each = merge(local.common_tags, {
      Name = "${local.name}-app"
      Role = "app"
    })

    content {
      key                 = tag.key
      value               = tag.value
      propagate_at_launch = true
    }
  }

  depends_on = [
    aws_db_instance.main,
    aws_s3_object.app,
    aws_iam_role_policy_attachment.app,
    aws_iam_role_policy_attachment.app_cloudwatch,
    aws_iam_role_policy_attachment.app_ssm,
    aws_ssm_parameter.db_host,
    aws_ssm_parameter.db_port,
    aws_ssm_parameter.db_name,
    aws_ssm_parameter.db_secret_arn,
    aws_ssm_parameter.cloudwatch_config,
  ]

  lifecycle {
    precondition {
      condition     = var.asg_min_size <= var.asg_desired_capacity && var.asg_desired_capacity <= var.asg_max_size
      error_message = "asg_min_size must be <= asg_desired_capacity <= asg_max_size."
    }

    precondition {
      condition     = var.asg_min_size >= 2
      error_message = "asg_min_size must be at least 2 so the application spans both Availability Zones."
    }
  }
}

resource "aws_autoscaling_policy" "cpu_target_tracking" {
  name                   = "${local.name}-cpu-target-tracking"
  autoscaling_group_name = aws_autoscaling_group.app.name
  policy_type            = "TargetTrackingScaling"

  estimated_instance_warmup = 180

  target_tracking_configuration {
    predefined_metric_specification {
      predefined_metric_type = "ASGAverageCPUUtilization"
    }

    target_value = 55
  }
}

resource "aws_autoscaling_policy" "requests_step_out" {
  name                      = "${local.name}-requests-step-out"
  autoscaling_group_name    = aws_autoscaling_group.app.name
  policy_type               = "StepScaling"
  adjustment_type           = "ChangeInCapacity"
  metric_aggregation_type   = "Average"
  estimated_instance_warmup = 120
  cooldown                  = 120

  step_adjustment {
    metric_interval_lower_bound = 0
    metric_interval_upper_bound = 400
    scaling_adjustment          = 1
  }

  step_adjustment {
    metric_interval_lower_bound = 400
    scaling_adjustment          = 2
  }
}
