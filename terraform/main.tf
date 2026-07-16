data "aws_vpc" "default" {
  default = true
}

data "aws_subnets" "default" {
  filter {
    name   = "vpc-id"
    values = [data.aws_vpc.default.id]
  }
}

# Compute security groups that will be attached to prod / staging containers and the dev server.
resource "aws_security_group" "prod_compute" {
  name_prefix = "${var.project_name}-prod-compute-"
  description = "Production application containers"
  vpc_id      = data.aws_vpc.default.id

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_security_group" "staging_compute" {
  name_prefix = "${var.project_name}-staging-compute-"
  description = "Staging application containers"
  vpc_id      = data.aws_vpc.default.id

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_security_group" "dev_server" {
  name_prefix = "${var.project_name}-dev-server-"
  description = "Dedicated development server"
  vpc_id      = data.aws_vpc.default.id

  lifecycle {
    create_before_destroy = true
  }
}

resource "aws_security_group_rule" "prod_compute_egress" {
  type              = "egress"
  from_port         = 3306
  to_port           = 3306
  protocol          = "tcp"
  cidr_blocks       = ["0.0.0.0/0"]
  security_group_id = aws_security_group.prod_compute.id
  description       = "Allow outbound MySQL traffic"
}

resource "aws_security_group_rule" "staging_compute_egress" {
  type              = "egress"
  from_port         = 3306
  to_port           = 3306
  protocol          = "tcp"
  cidr_blocks       = ["0.0.0.0/0"]
  security_group_id = aws_security_group.staging_compute.id
  description       = "Allow outbound MySQL traffic"
}

resource "aws_security_group_rule" "dev_server_egress" {
  type              = "egress"
  from_port         = 3306
  to_port           = 3306
  protocol          = "tcp"
  cidr_blocks       = ["0.0.0.0/0"]
  security_group_id = aws_security_group.dev_server.id
  description       = "Allow outbound MySQL traffic"
}

module "db_production" {
  source = "./modules/rds"

  env                     = "prod"
  project_name            = var.project_name
  vpc_id                  = data.aws_vpc.default.id
  subnet_ids              = data.aws_subnets.default.ids
  allocated_storage       = var.prod_allocated_storage
  instance_class          = var.prod_instance_class
  engine_version          = var.rds_engine_version
  multi_az                = true
  backup_retention_period = var.backup_retention_period
  create_read_replica     = true
  replica_instance_class  = "db.t4g.micro"

  # Primary only accepts writes from production compute.
  allowed_writer_security_group_ids = [aws_security_group.prod_compute.id]

  # Read replica accepts reads from production, staging, and the dev server.
  allowed_reader_security_group_ids = [
    aws_security_group.prod_compute.id,
    aws_security_group.staging_compute.id,
    aws_security_group.dev_server.id,
  ]
}

module "db_development" {
  source = "./modules/rds"

  env                     = "dev"
  project_name            = var.project_name
  vpc_id                  = data.aws_vpc.default.id
  subnet_ids              = data.aws_subnets.default.ids
  allocated_storage       = var.dev_allocated_storage
  instance_class          = var.dev_instance_class
  engine_version          = var.rds_engine_version
  multi_az                = false
  backup_retention_period = 1
  create_read_replica     = false

  # Dev database is only reachable from the dedicated dev server.
  allowed_writer_security_group_ids = [aws_security_group.dev_server.id]
  allowed_reader_security_group_ids = [aws_security_group.dev_server.id]
}
