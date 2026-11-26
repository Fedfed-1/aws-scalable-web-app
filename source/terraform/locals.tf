data "aws_availability_zones" "available" {
  state = "available"
}

data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

data "aws_ec2_managed_prefix_list" "cloudfront" {
  name = "com.amazonaws.global.cloudfront.origin-facing"
}

resource "random_id" "bucket_suffix" {
  byte_length = 3
}

resource "random_password" "origin_secret" {
  count   = var.enable_origin_secret ? 1 : 0
  length  = 32
  special = false
}

locals {
  name = "${var.project_name}-${var.environment}"
  azs  = slice(data.aws_availability_zones.available.names, 0, 2)

  public_subnet_cidrs   = [for index, az in local.azs : cidrsubnet(var.vpc_cidr, 8, index)]
  private_subnet_cidrs  = [for index, az in local.azs : cidrsubnet(var.vpc_cidr, 8, index + 10)]
  database_subnet_cidrs = [for index, az in local.azs : cidrsubnet(var.vpc_cidr, 8, index + 20)]

  ssm_prefix = "/${local.name}"
  app_port   = var.app_port

  enable_dns               = var.domain_name != "" && var.hosted_zone_id != ""
  cloudfront_cert_arn      = local.enable_dns ? one(aws_acm_certificate_validation.cloudfront[*].certificate_arn) : null
  static_bucket_name       = "${local.name}-static-${random_id.bucket_suffix.hex}"
  artifacts_bucket_name    = "${local.name}-artifacts-${random_id.bucket_suffix.hex}"
  app_artifact_key         = "app/taskboard.zip"
  static_files             = fileset("${path.module}/../static", "**")
  app_version              = substr(data.archive_file.app.output_base64sha256, 0, 12)
  nat_gateway_count        = var.single_nat_gateway ? 1 : 2
  database_identifier      = "${local.name}-db"
  database_final_snapshot  = "${local.name}-db-final"
  alarm_topic_name         = "${local.name}-alerts"
  cloudwatch_namespace     = "TaskBoard/${var.environment}"
  app_log_group_name       = "/aws/ec2/${local.name}/app"
  waf_log_group_name       = "aws-waf-logs-${local.name}"
  vpc_flow_log_group_name  = "/aws/vpc/${local.name}/flow-logs"
  instance_profile_name    = "${local.name}-app-instance-profile"
  cloudfront_origin_domain = aws_lb.app.dns_name

  static_content_types = {
    ".css"   = "text/css; charset=utf-8"
    ".js"    = "application/javascript; charset=utf-8"
    ".mjs"   = "application/javascript; charset=utf-8"
    ".svg"   = "image/svg+xml"
    ".png"   = "image/png"
    ".jpg"   = "image/jpeg"
    ".jpeg"  = "image/jpeg"
    ".ico"   = "image/x-icon"
    ".json"  = "application/json"
    ".txt"   = "text/plain; charset=utf-8"
    ".woff2" = "font/woff2"
    ".map"   = "application/json"
  }

  common_tags = merge(
    {
      Project     = var.project_name
      Environment = var.environment
      Application = "TaskBoard"
      ManagedBy   = "Terraform"
    },
    var.tags
  )
}

check "two_availability_zones" {
  assert {
    condition     = length(data.aws_availability_zones.available.names) >= 2
    error_message = "This architecture requires a region with at least two Availability Zones."
  }
}

check "dns_configuration" {
  assert {
    condition     = (var.domain_name == "") == (var.hosted_zone_id == "")
    error_message = "Set both domain_name and hosted_zone_id, or leave both empty to use the CloudFront domain name."
  }
}
