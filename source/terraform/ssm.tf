resource "aws_ssm_parameter" "db_host" {
  name        = "${local.ssm_prefix}/db/host"
  description = "Private RDS endpoint used by TaskBoard"
  type        = "String"
  value       = aws_db_instance.main.address

  tags = merge(local.common_tags, { Name = "${local.ssm_prefix}/db/host" })
}

resource "aws_ssm_parameter" "db_port" {
  name        = "${local.ssm_prefix}/db/port"
  description = "RDS MySQL port"
  type        = "String"
  value       = "3306"

  tags = merge(local.common_tags, { Name = "${local.ssm_prefix}/db/port" })
}

resource "aws_ssm_parameter" "db_name" {
  name        = "${local.ssm_prefix}/db/name"
  description = "TaskBoard database name"
  type        = "String"
  value       = var.db_name

  tags = merge(local.common_tags, { Name = "${local.ssm_prefix}/db/name" })
}

resource "aws_ssm_parameter" "db_secret_arn" {
  name        = "${local.ssm_prefix}/db/secret-arn"
  description = "Secrets Manager ARN holding the RDS master credentials"
  type        = "String"
  value       = aws_db_instance.main.master_user_secret[0].secret_arn

  tags = merge(local.common_tags, { Name = "${local.ssm_prefix}/db/secret-arn" })
}

resource "aws_ssm_parameter" "app_version" {
  name        = "${local.ssm_prefix}/app/version"
  description = "Currently deployed TaskBoard artifact version"
  type        = "String"
  value       = local.app_version

  tags = merge(local.common_tags, { Name = "${local.ssm_prefix}/app/version" })
}

resource "aws_ssm_parameter" "app_port" {
  name        = "${local.ssm_prefix}/app/port"
  description = "TaskBoard application port"
  type        = "String"
  value       = tostring(local.app_port)

  tags = merge(local.common_tags, { Name = "${local.ssm_prefix}/app/port" })
}
