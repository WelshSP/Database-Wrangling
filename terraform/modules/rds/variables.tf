variable "env" {
  description = "Environment name (e.g. prod, dev)"
  type        = string
}

variable "project_name" {
  description = "Prefix for resource naming"
  type        = string
  default     = "db-wrangle"
}

variable "vpc_id" {
  description = "VPC to deploy the RDS instance into"
  type        = string
}

variable "subnet_ids" {
  description = "List of subnet IDs for the DB subnet group"
  type        = list(string)
}

variable "allocated_storage" {
  description = "Allocated storage in GB"
  type        = number
}

variable "engine_version" {
  description = "RDS MySQL engine version"
  type        = string
  default     = "8.4.10"
}

variable "instance_class" {
  description = "RDS instance class for the primary"
  type        = string
}

variable "replica_instance_class" {
  description = "RDS instance class for the read replica"
  type        = string
  default     = "db.t4g.micro"
}

variable "multi_az" {
  description = "Enable Multi-AZ for the primary"
  type        = bool
  default     = false
}

variable "backup_retention_period" {
  description = "Days to retain automated backups"
  type        = number
  default     = 1
}

variable "create_read_replica" {
  description = "Create a read replica for this environment"
  type        = bool
  default     = false
}

variable "allowed_writer_security_group_ids" {
  description = "Security groups allowed to reach the primary writer port 3306"
  type        = list(string)
}

variable "allowed_reader_security_group_ids" {
  description = "Security groups allowed to reach the read replica port 3306"
  type        = list(string)
  default     = []
}
