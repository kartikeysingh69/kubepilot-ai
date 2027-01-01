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

output "ec2_instance_id" {
  description = "ID of the EC2 k3s host"
  value       = aws_instance.k3s.id
}

output "ec2_public_ip" {
  description = "Public IP of the EC2 k3s host"
  value       = aws_instance.k3s.public_ip
}

output "rds_endpoint" {
  description = "Private RDS MySQL endpoint (host:port)"
  value       = aws_db_instance.mysql.endpoint
}

output "rds_address" {
  description = "Private RDS MySQL hostname"
  value       = aws_db_instance.mysql.address
}

output "backups_bucket_name" {
  description = "S3 bucket name for nightly MySQL backups"
  value       = aws_s3_bucket.backups.bucket
}

output "ec2_iam_role_arn" {
  description = "Least-privilege IAM role ARN attached to EC2"
  value       = aws_iam_role.ec2.arn
}

output "github_actions_role_arn" {
  description = "IAM Role ARN assumed by GitHub Actions via OIDC (main branch only)"
  value       = aws_iam_role.github_actions.arn
}
