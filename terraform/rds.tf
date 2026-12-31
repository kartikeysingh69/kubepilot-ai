# DB Subnet Group spanning BOTH private subnets (ap-south-1a + ap-south-1b).
resource "aws_db_subnet_group" "main" {
  name        = "${var.project_name}-db-subnet-group"
  description = "Private subnets for KubePilot RDS MySQL"
  subnet_ids  = aws_subnet.private[*].id

  tags = {
    Name = "${var.project_name}-db-subnet-group"
  }
}

# Private RDS MySQL 8.4 (matches local Docker Compose / Minikube MySQL 8.4).
# - publicly_accessible = false (NO public IP, NO route to internet!)
# - vpc_security_group_ids = [rds_sg] (port 3306 ONLY from ec2_sg)
# - password passed via sensitive variable (never in Git)
resource "aws_db_instance" "mysql" {
  identifier                 = "${var.project_name}-mysql"
  engine                     = "mysql"
  engine_version             = var.rds_engine_version
  instance_class             = var.rds_instance_class
  allocated_storage          = 20
  storage_type               = "gp3"
  storage_encrypted          = true
  db_name                    = var.db_name
  username                   = var.db_username
  password                   = var.db_password
  port                       = 3306
  db_subnet_group_name       = aws_db_subnet_group.main.name
  vpc_security_group_ids     = [aws_security_group.rds.id]
  publicly_accessible        = false
  multi_az                   = false
  backup_retention_period    = 1
  deletion_protection        = false
  skip_final_snapshot        = true
  auto_minor_version_upgrade = true
  apply_immediately          = true

  tags = {
    Name = "${var.project_name}-mysql"
  }
}
