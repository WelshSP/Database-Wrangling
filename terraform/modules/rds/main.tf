terraform {
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = ">= 3.0"
    }
  }
}

resource "aws_db_subnet_group" "this" {
  name        = "${var.project_name}-${var.env}-subnet-group"
  subnet_ids  = var.subnet_ids
  description = "Subnet group for ${var.env} RDS instance"

  tags = {
    Name        = "${var.project_name}-${var.env}-subnet-group"
    Environment = var.env
    ManagedBy   = "terraform"
  }
}

resource "aws_security_group" "primary" {
  name_prefix = "${var.project_name}-${var.env}-primary-"
  description = "Security group for the ${var.env} primary RDS instance"
  vpc_id      = var.vpc_id

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name        = "${var.project_name}-${var.env}-primary-sg"
    Environment = var.env
    ManagedBy   = "terraform"
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_security_group_rule" "primary_ingress" {
  count                    = length(var.allowed_writer_security_group_ids)
  type                     = "ingress"
  from_port                = 3306
  to_port                  = 3306
  protocol                 = "tcp"
  source_security_group_id = var.allowed_writer_security_group_ids[count.index]
  security_group_id        = aws_security_group.primary.id
  description              = "MySQL writer ingress from ${var.allowed_writer_security_group_ids[count.index]}"
}

resource "aws_security_group" "replica" {
  count       = var.create_read_replica ? 1 : 0
  name_prefix = "${var.project_name}-${var.env}-replica-"
  description = "Security group for the ${var.env} read replica"
  vpc_id      = var.vpc_id

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name        = "${var.project_name}-${var.env}-replica-sg"
    Environment = var.env
    ManagedBy   = "terraform"
  }

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_security_group_rule" "replica_ingress" {
  count                    = var.create_read_replica ? length(var.allowed_reader_security_group_ids) : 0
  type                     = "ingress"
  from_port                = 3306
  to_port                  = 3306
  protocol                 = "tcp"
  source_security_group_id = var.allowed_reader_security_group_ids[count.index]
  security_group_id        = aws_security_group.replica[0].id
  description              = "MySQL reader ingress from ${var.allowed_reader_security_group_ids[count.index]}"
}

resource "random_password" "master" {
  length           = 16
  special          = true
  override_special = "!#$%&*()-_=+[]{}<>:?"
}

resource "aws_db_instance" "primary" {
  identifier              = "${var.project_name}-${var.env}-primary"
  engine                  = "mysql"
  engine_version          = var.engine_version
  port                    = 3306
  instance_class          = var.instance_class
  allocated_storage       = var.allocated_storage
  storage_type            = "gp3"
  multi_az                = var.multi_az
  backup_retention_period = var.backup_retention_period
  username                = "admin"
  password                = random_password.master.result
  db_subnet_group_name    = aws_db_subnet_group.this.name
  vpc_security_group_ids  = [aws_security_group.primary.id]
  publicly_accessible     = false
  skip_final_snapshot     = true
  apply_immediately       = true

  tags = {
    Name        = "${var.project_name}-${var.env}-primary"
    Environment = var.env
    ManagedBy   = "terraform"
  }
}

resource "aws_db_instance" "replica" {
  count                  = var.create_read_replica ? 1 : 0
  identifier             = "${var.project_name}-${var.env}-replica"
  replicate_source_db    = aws_db_instance.primary.arn
  instance_class         = var.replica_instance_class
  storage_type           = "gp3"
  publicly_accessible    = false
  skip_final_snapshot    = true
  apply_immediately      = true
  vpc_security_group_ids = [aws_security_group.replica[0].id]

  tags = {
    Name        = "${var.project_name}-${var.env}-replica"
    Environment = var.env
    ManagedBy   = "terraform"
  }
}
