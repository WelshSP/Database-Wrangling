output "prod_primary_endpoint" {
  description = "Writer endpoint for the production primary"
  value       = module.db_production.primary_endpoint
}

output "prod_replica_endpoint" {
  description = "Reader endpoint for the production read replica"
  value       = module.db_production.replica_endpoint
}

output "dev_endpoint" {
  description = "Endpoint for the development database"
  value       = module.db_development.primary_endpoint
}

output "prod_compute_security_group_id" {
  description = "Attach this security group to production containers"
  value       = aws_security_group.prod_compute.id
}

output "staging_compute_security_group_id" {
  description = "Attach this security group to staging containers"
  value       = aws_security_group.staging_compute.id
}

output "dev_server_security_group_id" {
  description = "Attach this security group to the dedicated dev server"
  value       = aws_security_group.dev_server.id
}

output "prod_master_password" {
  description = "Master password for the production primary (sensitive)"
  value       = module.db_production.master_password
  sensitive   = true
}

output "dev_master_password" {
  description = "Master password for the development database (sensitive)"
  value       = module.db_development.master_password
  sensitive   = true
}
