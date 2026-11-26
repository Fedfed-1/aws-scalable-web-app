resource "aws_db_subnet_group" "main" {
  name        = "${local.name}-db-subnets"
  description = "Private database subnets in two Availability Zones"
  subnet_ids  = aws_subnet.database[*].id

  tags = merge(local.common_tags, { Name = "${local.name}-db-subnets" })
}

resource "aws_db_parameter_group" "main" {
  name        = "${local.name}-mysql8"
  family      = "mysql8.0"
  description = "TaskBoard MySQL 8.0 settings"

  parameter {
    name  = "character_set_server"
    value = "utf8mb4"
  }

  parameter {
    name  = "collation_server"
    value = "utf8mb4_unicode_ci"
  }

  parameter {
    name  = "slow_query_log"
    value = "1"
  }

  parameter {
    name  = "long_query_time"
    value = "2"
  }

  parameter {
    name  = "max_connections"
    value = "120"
  }

  tags = merge(local.common_tags, { Name = "${local.name}-mysql8" })
}

resource "aws_cloudwatch_log_group" "rds_error" {
  name              = "/aws/rds/instance/${local.database_identifier}/error"
  retention_in_days = var.log_retention_days

  tags = merge(local.common_tags, { Name = "${local.name}-rds-error-logs" })
}

resource "aws_cloudwatch_log_group" "rds_slowquery" {
  name              = "/aws/rds/instance/${local.database_identifier}/slowquery"
  retention_in_days = var.log_retention_days

  tags = merge(local.common_tags, { Name = "${local.name}-rds-slow-logs" })
}

resource "aws_db_instance" "main" {
  identifier = local.database_identifier

  engine         = "mysql"
  engine_version = var.rds_engine_version
  instance_class = var.rds_instance_class

  allocated_storage     = var.rds_allocated_storage
  max_allocated_storage = var.rds_max_allocated_storage
  storage_type          = "gp3"
  storage_encrypted     = true

  db_name  = var.db_name
  username = var.db_username
  port     = 3306

  manage_master_user_password = true

  multi_az            = true
  publicly_accessible = false

  db_subnet_group_name   = aws_db_subnet_group.main.name
  vpc_security_group_ids = [aws_security_group.database.id]
  parameter_group_name   = aws_db_parameter_group.main.name

  backup_retention_period  = var.rds_backup_retention_period
  backup_window            = "03:00-04:00"
  maintenance_window       = "Sun:04:30-Sun:05:30"
  copy_tags_to_snapshot    = true
  delete_automated_backups = true

  auto_minor_version_upgrade = true
  apply_immediately          = false

  enabled_cloudwatch_logs_exports = ["error", "slowquery"]

  performance_insights_enabled          = var.rds_performance_insights
  performance_insights_retention_period = var.rds_performance_insights ? 7 : null

  deletion_protection       = var.rds_deletion_protection
  skip_final_snapshot       = var.rds_skip_final_snapshot
  final_snapshot_identifier = var.rds_skip_final_snapshot ? null : local.database_final_snapshot

  tags = merge(local.common_tags, { Name = local.database_identifier })

  depends_on = [
    aws_cloudwatch_log_group.rds_error,
    aws_cloudwatch_log_group.rds_slowquery,
  ]
}
