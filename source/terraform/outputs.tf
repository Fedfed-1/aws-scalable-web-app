output "app_url" {
  description = "Public HTTPS URL for the application (custom domain when configured, otherwise the CloudFront domain)."
  value       = local.enable_dns ? "https://${var.domain_name}" : "https://${aws_cloudfront_distribution.main.domain_name}"
}

output "cloudfront_domain_name" {
  description = "CloudFront distribution domain name."
  value       = aws_cloudfront_distribution.main.domain_name
}

output "cloudfront_distribution_id" {
  description = "CloudFront distribution ID (useful for cache invalidations)."
  value       = aws_cloudfront_distribution.main.id
}

output "alb_dns_name" {
  description = "DNS name of the internet-facing Application Load Balancer."
  value       = aws_lb.app.dns_name
}

output "alb_zone_id" {
  description = "Canonical hosted zone ID of the ALB (for Route 53 alias records)."
  value       = aws_lb.app.zone_id
}

output "vpc_id" {
  description = "VPC ID."
  value       = aws_vpc.main.id
}

output "public_subnet_ids" {
  description = "Public subnet IDs hosting the ALB and NAT gateways."
  value       = aws_subnet.public[*].id
}

output "private_subnet_ids" {
  description = "Private application subnet IDs hosting the Auto Scaling group."
  value       = aws_subnet.private[*].id
}

output "database_subnet_ids" {
  description = "Private database subnet IDs used by the RDS subnet group."
  value       = aws_subnet.database[*].id
}

output "database_endpoint" {
  description = "Private RDS MySQL endpoint."
  value       = aws_db_instance.main.address
}

output "database_secret_arn" {
  description = "Secrets Manager ARN containing the RDS master credentials."
  value       = aws_db_instance.main.master_user_secret[0].secret_arn
  sensitive   = true
}

output "autoscaling_group_name" {
  description = "Name of the application Auto Scaling group."
  value       = aws_autoscaling_group.app.name
}

output "launch_template_id" {
  description = "ID of the application launch template."
  value       = aws_launch_template.app.id
}

output "target_group_arn" {
  description = "ARN of the ALB target group."
  value       = aws_lb_target_group.app.arn
}

output "waf_web_acl_arn" {
  description = "ARN of the regional AWS WAF web ACL attached to the ALB."
  value       = aws_wafv2_web_acl.alb.arn
}

output "alerts_topic_arn" {
  description = "SNS topic that receives CloudWatch alarm notifications."
  value       = aws_sns_topic.alerts.arn
}

output "dashboard_name" {
  description = "CloudWatch dashboard name."
  value       = aws_cloudwatch_dashboard.main.dashboard_name
}

output "static_bucket_name" {
  description = "Private S3 bucket behind CloudFront."
  value       = aws_s3_bucket.static.id
}

output "artifacts_bucket_name" {
  description = "Private S3 bucket holding the application artifact and ALB logs."
  value       = aws_s3_bucket.artifacts.id
}

output "instance_role_arn" {
  description = "IAM role attached to application instances."
  value       = aws_iam_role.app.arn
}

output "ssm_parameter_prefix" {
  description = "Parameter Store prefix used for runtime configuration."
  value       = local.ssm_prefix
}

output "health_check_url" {
  description = "Public health endpoint used by the ALB and Route 53."
  value       = "${local.enable_dns ? "https://${var.domain_name}" : "https://${aws_cloudfront_distribution.main.domain_name}"}/api/health"
}

output "deployed_app_version" {
  description = "Content hash prefix of the deployed application artifact."
  value       = local.app_version
}

output "database_final_snapshot_identifier" {
  description = "Final snapshot name created when the database is destroyed without skipping snapshots."
  value       = local.database_final_snapshot
}
