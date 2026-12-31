output "vpc_id" {
  description = "ID of the KubePilot VPC"
  value       = aws_vpc.main.id
}

output "public_subnet_id" {
  description = "ID of the public subnet (EC2 k3s host)"
  value       = aws_subnet.public.id
}

output "private_subnet_ids" {
  description = "IDs of the two private subnets (RDS MySQL)"
  value       = aws_subnet.private[*].id
}

output "ec2_security_group_id" {
  description = "Security Group ID for EC2"
  value       = aws_security_group.ec2.id
}

output "rds_security_group_id" {
  description = "Security Group ID for private RDS MySQL"
  value       = aws_security_group.rds.id
}
