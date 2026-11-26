resource "aws_lb" "app" {
  name               = "${local.name}-alb"
  internal           = false
  load_balancer_type = "application"
  security_groups    = [aws_security_group.alb.id]
  subnets            = aws_subnet.public[*].id

  enable_deletion_protection = false
  enable_http2               = true
  drop_invalid_header_fields = true
  idle_timeout               = 60

  access_logs {
    bucket  = aws_s3_bucket.artifacts.id
    prefix  = "alb-logs"
    enabled = true
  }

  tags = merge(local.common_tags, { Name = "${local.name}-alb" })

  depends_on = [aws_s3_bucket_policy.artifacts]
}

resource "aws_lb_target_group" "app" {
  name     = "${local.name}-tg"
  port     = local.app_port
  protocol = "HTTP"
  vpc_id   = aws_vpc.main.id

  target_type                   = "instance"
  deregistration_delay          = 30
  load_balancing_algorithm_type = "least_outstanding_requests"

  health_check {
    enabled             = true
    path                = "/api/health"
    port                = "traffic-port"
    protocol            = "HTTP"
    matcher             = "200"
    interval            = 30
    timeout             = 6
    healthy_threshold   = 2
    unhealthy_threshold = 5
  }

  tags = merge(local.common_tags, { Name = "${local.name}-tg" })
}

resource "aws_lb_listener" "http" {
  load_balancer_arn = aws_lb.app.arn
  port              = 80
  protocol          = "HTTP"

  dynamic "default_action" {
    for_each = var.enable_origin_secret ? [1] : []

    content {
      type = "fixed-response"

      fixed_response {
        content_type = "text/plain"
        message_body = "Direct origin access is not permitted. Use the CloudFront distribution URL."
        status_code  = "403"
      }
    }
  }

  dynamic "default_action" {
    for_each = var.enable_origin_secret ? [] : [1]

    content {
      type = "forward"

      forward {
        target_group {
          arn = aws_lb_target_group.app.arn
        }
      }
    }
  }

  tags = merge(local.common_tags, { Name = "${local.name}-http-listener" })
}

resource "aws_lb_listener_rule" "cloudfront_origin" {
  count = var.enable_origin_secret ? 1 : 0

  listener_arn = aws_lb_listener.http.arn
  priority     = 10

  action {
    type = "forward"

    forward {
      target_group {
        arn = aws_lb_target_group.app.arn
      }
    }
  }

  condition {
    http_header {
      http_header_name = "X-Origin-Verify"
      values           = [random_password.origin_secret[0].result]
    }
  }

  tags = merge(local.common_tags, { Name = "${local.name}-cloudfront-origin-rule" })
}
