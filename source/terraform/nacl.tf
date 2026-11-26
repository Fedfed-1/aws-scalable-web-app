locals {
  public_nacl_ingress = [
    { rule = 100, protocol = "tcp", from = 80, to = 80, cidr = "0.0.0.0/0", description = "HTTP from the internet and CloudFront" },
    { rule = 110, protocol = "tcp", from = 443, to = 443, cidr = "0.0.0.0/0", description = "HTTPS from the internet" },
    { rule = 120, protocol = "tcp", from = 1024, to = 65535, cidr = "0.0.0.0/0", description = "Return traffic to NAT gateways" },
    { rule = 130, protocol = "tcp", from = 1024, to = 65535, cidr = var.vpc_cidr, description = "Return traffic from private subnets" },
    { rule = 140, protocol = "udp", from = 1024, to = 65535, cidr = var.vpc_cidr, description = "UDP return traffic" },
  ]

  public_nacl_egress = [
    { rule = 100, protocol = "tcp", from = local.app_port, to = local.app_port, cidr = var.vpc_cidr, description = "Requests to application instances" },
    { rule = 110, protocol = "tcp", from = 80, to = 80, cidr = "0.0.0.0/0", description = "NAT egress HTTP" },
    { rule = 120, protocol = "tcp", from = 443, to = 443, cidr = "0.0.0.0/0", description = "NAT egress HTTPS" },
    { rule = 130, protocol = "tcp", from = 1024, to = 65535, cidr = "0.0.0.0/0", description = "Responses to internet clients" },
    { rule = 140, protocol = "tcp", from = 1024, to = 65535, cidr = var.vpc_cidr, description = "Return traffic into the VPC" },
    { rule = 150, protocol = "udp", from = 1024, to = 65535, cidr = var.vpc_cidr, description = "UDP return traffic into the VPC" },
  ]

  private_nacl_ingress = [
    { rule = 100, protocol = "tcp", from = local.app_port, to = local.app_port, cidr = local.public_subnet_cidrs[0], description = "ALB traffic from AZ a" },
    { rule = 101, protocol = "tcp", from = local.app_port, to = local.app_port, cidr = local.public_subnet_cidrs[1], description = "ALB traffic from AZ b" },
    { rule = 110, protocol = "tcp", from = 3306, to = 3306, cidr = local.database_subnet_cidrs[0], description = "MySQL responses from AZ a" },
    { rule = 111, protocol = "tcp", from = 3306, to = 3306, cidr = local.database_subnet_cidrs[1], description = "MySQL responses from AZ b" },
    { rule = 120, protocol = "tcp", from = 1024, to = 65535, cidr = var.vpc_cidr, description = "NAT, DNS and endpoint return traffic" },
    { rule = 130, protocol = "udp", from = 1024, to = 65535, cidr = var.vpc_cidr, description = "UDP return traffic" },
  ]

  private_nacl_egress = [
    { rule = 100, protocol = "tcp", from = 3306, to = 3306, cidr = local.database_subnet_cidrs[0], description = "MySQL to AZ a" },
    { rule = 101, protocol = "tcp", from = 3306, to = 3306, cidr = local.database_subnet_cidrs[1], description = "MySQL to AZ b" },
    { rule = 110, protocol = "tcp", from = 443, to = 443, cidr = "0.0.0.0/0", description = "HTTPS via NAT for SSM, Secrets Manager and CloudWatch" },
    { rule = 120, protocol = "tcp", from = 80, to = 80, cidr = "0.0.0.0/0", description = "HTTP package repositories via NAT" },
    { rule = 130, protocol = "tcp", from = local.app_port, to = local.app_port, cidr = local.public_subnet_cidrs[0], description = "Responses to ALB in AZ a" },
    { rule = 131, protocol = "tcp", from = local.app_port, to = local.app_port, cidr = local.public_subnet_cidrs[1], description = "Responses to ALB in AZ b" },
    { rule = 140, protocol = "tcp", from = 1024, to = 65535, cidr = var.vpc_cidr, description = "Return traffic inside the VPC" },
    { rule = 150, protocol = "udp", from = 53, to = 53, cidr = var.vpc_cidr, description = "DNS to the VPC resolver" },
    { rule = 160, protocol = "udp", from = 123, to = 123, cidr = "169.254.169.123/32", description = "Amazon Time Sync" },
    { rule = 170, protocol = "udp", from = 1024, to = 65535, cidr = var.vpc_cidr, description = "UDP return traffic" },
  ]

  database_nacl_ingress = [
    { rule = 100, protocol = "tcp", from = 3306, to = 3306, cidr = local.private_subnet_cidrs[0], description = "MySQL from application AZ a" },
    { rule = 101, protocol = "tcp", from = 3306, to = 3306, cidr = local.private_subnet_cidrs[1], description = "MySQL from application AZ b" },
    { rule = 110, protocol = "tcp", from = 3306, to = 3306, cidr = local.database_subnet_cidrs[0], description = "Multi-AZ replication in AZ a" },
    { rule = 111, protocol = "tcp", from = 3306, to = 3306, cidr = local.database_subnet_cidrs[1], description = "Multi-AZ replication in AZ b" },
    { rule = 120, protocol = "tcp", from = 1024, to = 65535, cidr = var.vpc_cidr, description = "TCP return traffic" },
    { rule = 130, protocol = "udp", from = 1024, to = 65535, cidr = var.vpc_cidr, description = "UDP return traffic" },
  ]

  database_nacl_egress = [
    { rule = 100, protocol = "tcp", from = 3306, to = 3306, cidr = local.private_subnet_cidrs[0], description = "MySQL responses to application AZ a" },
    { rule = 101, protocol = "tcp", from = 3306, to = 3306, cidr = local.private_subnet_cidrs[1], description = "MySQL responses to application AZ b" },
    { rule = 110, protocol = "tcp", from = 3306, to = 3306, cidr = local.database_subnet_cidrs[0], description = "Multi-AZ replication to AZ a" },
    { rule = 111, protocol = "tcp", from = 3306, to = 3306, cidr = local.database_subnet_cidrs[1], description = "Multi-AZ replication to AZ b" },
    { rule = 120, protocol = "tcp", from = 1024, to = 65535, cidr = var.vpc_cidr, description = "TCP return traffic" },
    { rule = 130, protocol = "udp", from = 53, to = 53, cidr = var.vpc_cidr, description = "DNS to the VPC resolver" },
    { rule = 140, protocol = "udp", from = 1024, to = 65535, cidr = var.vpc_cidr, description = "UDP return traffic" },
    { rule = 150, protocol = "tcp", from = 443, to = 443, cidr = var.vpc_cidr, description = "AWS service endpoints inside the VPC" },
  ]
}

resource "aws_network_acl" "public" {
  vpc_id = aws_vpc.main.id

  dynamic "ingress" {
    for_each = local.public_nacl_ingress
    content {
      rule_no    = ingress.value.rule
      protocol   = ingress.value.protocol
      action     = "allow"
      cidr_block = ingress.value.cidr
      from_port  = ingress.value.from
      to_port    = ingress.value.to
    }
  }

  dynamic "egress" {
    for_each = local.public_nacl_egress
    content {
      rule_no    = egress.value.rule
      protocol   = egress.value.protocol
      action     = "allow"
      cidr_block = egress.value.cidr
      from_port  = egress.value.from
      to_port    = egress.value.to
    }
  }

  tags = merge(local.common_tags, { Name = "${local.name}-public-nacl" })
}

resource "aws_network_acl" "private" {
  vpc_id = aws_vpc.main.id

  dynamic "ingress" {
    for_each = local.private_nacl_ingress
    content {
      rule_no    = ingress.value.rule
      protocol   = ingress.value.protocol
      action     = "allow"
      cidr_block = ingress.value.cidr
      from_port  = ingress.value.from
      to_port    = ingress.value.to
    }
  }

  dynamic "egress" {
    for_each = local.private_nacl_egress
    content {
      rule_no    = egress.value.rule
      protocol   = egress.value.protocol
      action     = "allow"
      cidr_block = egress.value.cidr
      from_port  = egress.value.from
      to_port    = egress.value.to
    }
  }

  tags = merge(local.common_tags, { Name = "${local.name}-app-nacl" })
}

resource "aws_network_acl" "database" {
  vpc_id = aws_vpc.main.id

  dynamic "ingress" {
    for_each = local.database_nacl_ingress
    content {
      rule_no    = ingress.value.rule
      protocol   = ingress.value.protocol
      action     = "allow"
      cidr_block = ingress.value.cidr
      from_port  = ingress.value.from
      to_port    = ingress.value.to
    }
  }

  dynamic "egress" {
    for_each = local.database_nacl_egress
    content {
      rule_no    = egress.value.rule
      protocol   = egress.value.protocol
      action     = "allow"
      cidr_block = egress.value.cidr
      from_port  = egress.value.from
      to_port    = egress.value.to
    }
  }

  tags = merge(local.common_tags, { Name = "${local.name}-database-nacl" })
}

resource "aws_network_acl_association" "public" {
  count = 2

  network_acl_id = aws_network_acl.public.id
  subnet_id      = aws_subnet.public[count.index].id
}

resource "aws_network_acl_association" "private" {
  count = 2

  network_acl_id = aws_network_acl.private.id
  subnet_id      = aws_subnet.private[count.index].id
}

resource "aws_network_acl_association" "database" {
  count = 2

  network_acl_id = aws_network_acl.database.id
  subnet_id      = aws_subnet.database[count.index].id
}
