variable "project_name" {
  description = "Short lowercase project name used as the prefix for all resources."
  type        = string
  default     = "taskboard"

  validation {
    condition     = can(regex("^[a-z0-9-]{3,20}$", var.project_name))
    error_message = "project_name must be 3-20 characters of lowercase letters, digits or hyphens."
  }
}

variable "environment" {
  description = "Deployment environment suffix (for example dev, staging or prod)."
  type        = string
  default     = "prod"

  validation {
    condition     = can(regex("^[a-z0-9-]{2,8}$", var.environment))
    error_message = "environment must be 2-8 characters of lowercase letters, digits or hyphens."
  }
}

variable "aws_region" {
  description = "Primary AWS region for the VPC, compute and database."
  type        = string
  default     = "us-east-1"
}

variable "vpc_cidr" {
  description = "CIDR range for the VPC. The plan carves /24 public, private and database subnets from it."
  type        = string
  default     = "10.0.0.0/16"

  validation {
    condition     = can(cidrhost(var.vpc_cidr, 0))
    error_message = "vpc_cidr must be a valid IPv4 CIDR block."
  }
}

variable "single_nat_gateway" {
  description = "Use one NAT gateway instead of one per Availability Zone. Cheaper, but the remaining AZ loses egress if the NAT AZ fails."
  type        = bool
  default     = false
}

variable "instance_type" {
  description = "EC2 instance type for the application Auto Scaling group."
  type        = string
  default     = "t3.micro"
}

variable "app_port" {
  description = "TCP port the Node.js application listens on inside the private subnets."
  type        = number
  default     = 3000

  validation {
    condition     = var.app_port > 1024 && var.app_port <= 65535
    error_message = "app_port must be an unprivileged TCP port above 1024."
  }
}

variable "asg_min_size" {
  description = "Minimum number of application instances."
  type        = number
  default     = 2
}

variable "asg_desired_capacity" {
  description = "Desired number of application instances at creation time."
  type        = number
  default     = 2
}

variable "asg_max_size" {
  description = "Maximum number of application instances."
  type        = number
  default     = 6
}

variable "root_volume_size" {
  description = "Encrypted gp3 root volume size in GiB for each application instance."
  type        = number
  default     = 20
}

variable "alb_allow_public_access" {
  description = "Also allow direct internet access to the ALB (useful for testing). CloudFront is always allowed."
  type        = bool
  default     = false
}

variable "enable_origin_secret" {
  description = "Require the CloudFront-injected X-Origin-Verify header on the ALB listener. Direct ALB requests receive 403."
  type        = bool
  default     = true
}

variable "rds_instance_class" {
  description = "RDS instance class. Multi-AZ doubles the compute cost."
  type        = string
  default     = "db.t4g.micro"
}

variable "rds_engine_version" {
  description = "MySQL major version used by the Multi-AZ RDS instance."
  type        = string
  default     = "8.0"
}

variable "rds_allocated_storage" {
  description = "Initial RDS storage in GiB."
  type        = number
  default     = 20
}

variable "rds_max_allocated_storage" {
  description = "Upper storage autoscaling limit in GiB."
  type        = number
  default     = 100
}

variable "db_name" {
  description = "Application database name."
  type        = string
  default     = "taskboard"

  validation {
    condition     = can(regex("^[a-zA-Z][a-zA-Z0-9_]{1,63}$", var.db_name))
    error_message = "db_name must start with a letter and contain only letters, digits or underscores."
  }
}

variable "db_username" {
  description = "RDS master username. The password is generated and stored by Secrets Manager."
  type        = string
  default     = "appadmin"

  validation {
    condition     = can(regex("^[a-zA-Z][a-zA-Z0-9_]{2,31}$", var.db_username))
    error_message = "db_username must be 3-32 characters and start with a letter."
  }
}

variable "rds_backup_retention_period" {
  description = "Days of automated RDS backups to retain."
  type        = number
  default     = 7
}

variable "rds_deletion_protection" {
  description = "Enable RDS deletion protection. Disable it before running terraform destroy."
  type        = bool
  default     = true
}

variable "rds_skip_final_snapshot" {
  description = "Skip the final RDS snapshot on destroy. Set to true only for disposable environments."
  type        = bool
  default     = false
}

variable "rds_performance_insights" {
  description = "Enable Performance Insights with the free 7-day retention period."
  type        = bool
  default     = true
}

variable "cloudfront_price_class" {
  description = "CloudFront edge coverage. PriceClass_100 is the lowest-cost US/Europe option."
  type        = string
  default     = "PriceClass_100"

  validation {
    condition     = contains(["PriceClass_100", "PriceClass_200", "PriceClass_All"], var.cloudfront_price_class)
    error_message = "cloudfront_price_class must be PriceClass_100, PriceClass_200 or PriceClass_All."
  }
}

variable "domain_name" {
  description = "Optional custom domain for CloudFront (for example app.example.com). Leave empty to use the CloudFront domain name."
  type        = string
  default     = ""

  validation {
    condition     = var.domain_name == "" || can(regex("^[a-z0-9][a-z0-9.-]+\\.[a-z]{2,}$", var.domain_name))
    error_message = "domain_name must be empty or a valid lowercase DNS name."
  }
}

variable "hosted_zone_id" {
  description = "Optional Route 53 hosted zone ID for domain_name. Required when domain_name is set."
  type        = string
  default     = ""
}

variable "create_origin_alias" {
  description = "Create an origin.<domain> Route 53 alias to the ALB for direct-origin testing. Only useful with alb_allow_public_access and enable_origin_secret disabled."
  type        = bool
  default     = false
}

variable "alarm_email_addresses" {
  description = "Email addresses subscribed to the CloudWatch alarm SNS topic. Subscriptions require confirmation."
  type        = list(string)
  default     = []

  validation {
    condition     = alltrue([for email in var.alarm_email_addresses : can(regex("^[^@\\s]+@[^@\\s]+\\.[^@\\s]+$", email))])
    error_message = "Every alarm_email_addresses entry must be a valid email address."
  }
}

variable "enable_budget" {
  description = "Create an AWS Budget with monthly cost notifications."
  type        = bool
  default     = true
}

variable "monthly_budget_usd" {
  description = "Monthly cost budget in USD used for budget notifications."
  type        = number
  default     = 150
}

variable "waf_rate_limit" {
  description = "Maximum requests from one client IP in any 5-minute window before WAF blocks it."
  type        = number
  default     = 2000
}

variable "enable_vpc_flow_logs" {
  description = "Send VPC flow logs to CloudWatch Logs."
  type        = bool
  default     = true
}

variable "log_retention_days" {
  description = "CloudWatch Logs retention for application, WAF and VPC flow logs."
  type        = number
  default     = 30

  validation {
    condition     = contains([1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365], var.log_retention_days)
    error_message = "log_retention_days must be a retention period supported by CloudWatch Logs."
  }
}

variable "force_destroy_buckets" {
  description = "Allow Terraform to delete non-empty S3 buckets during destroy. Set to true only when tearing down the demo."
  type        = bool
  default     = false
}

variable "tags" {
  description = "Additional tags merged into resources that support tagging."
  type        = map(string)
  default     = {}
}
