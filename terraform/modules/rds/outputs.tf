output "primary_endpoint" {
  description = "Endpoint (host:port) of the primary RDS instance"
  value       = aws_db_instance.primary.endpoint
}

output "replica_endpoint" {
  description = "Endpoint (host:port) of the read replica, if created"
  value       = var.create_read_replica ? "${aws_db_instance.replica[0].endpoint}" : ""
}

output "primary_security_group_id" {
  description = "Security group ID of the primary RDS instance"
  value       = aws_security_group.primary.id
}

output "replica_security_group_id" {
  description = "Security group ID of the read replica, if created"
  value       = var.create_read_replica ? aws_security_group.replica[0].id : ""
}

output "master_password" {
  description = "Generated master password for the RDS instance"
  value       = random_password.master.result
  sensitive   = true
}
