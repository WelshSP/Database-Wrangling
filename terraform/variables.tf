variable "region" {
  description = "AWS region for all resources"
  type        = string
  default     = "us-west-2"
}

variable "project_name" {
  description = "Prefix used in resource names and tags"
  type        = string
  default     = "db-wrangle"
}

variable "prod_instance_class" {
  description = "RDS instance class for the production primary"
  type        = string
  default     = "db.t4g.small"
}

variable "prod_allocated_storage" {
  description = "Storage in GB for the production primary"
  type        = number
  default     = 50
}

variable "dev_instance_class" {
  description = "RDS instance class for the development database"
  type        = string
  default     = "db.t4g.micro"
}

variable "dev_allocated_storage" {
  description = "Storage in GB for the development database"
  type        = number
  default     = 20
}

variable "backup_retention_period" {
  description = "Days to retain automated backups"
  type        = number
  default     = 7
}

variable "rds_engine_version" {
  description = "RDS MySQL engine version; 8.4.x for MySQL 8.4"
  type        = string
  default     = "8.4.10"
}
