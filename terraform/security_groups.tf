# Security Group for EC2 (public subnet):
# - SSH (22): ONLY from Kartik's own /32 IP (never 0.0.0.0/0)
# - HTTP (80) & HTTPS (443): open for web traffic + Let's Encrypt TLS
# - Egress: all outbound allowed (apt/k3s/GHCR/Gemini/RDS)
resource "aws_security_group" "ec2" {
  name        = "${var.project_name}-ec2-sg"
  description = "SSH from owner IP only; HTTP/HTTPS public for Nginx reverse proxy"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "SSH from owner IP only"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.my_ip_cidr]
  }

  ingress {
    description = "HTTP (redirects to HTTPS + ACME challenge)"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "HTTPS (Nginx TLS to k3s)"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    description = "Allow all outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.project_name}-ec2-sg"
  }
}

# Security Group for RDS MySQL (private subnets):
# - Port 3306 allowed ONLY from the EC2 Security Group (NEVER from the internet!)
resource "aws_security_group" "rds" {
  name        = "${var.project_name}-rds-sg"
  description = "MySQL 3306 reachable ONLY from the EC2 Security Group"
  vpc_id      = aws_vpc.main.id

  ingress {
    description     = "MySQL from EC2 k3s node only"
    from_port       = 3306
    to_port         = 3306
    protocol        = "tcp"
    security_groups = [aws_security_group.ec2.id]
  }

  tags = {
    Name = "${var.project_name}-rds-sg"
  }
}
