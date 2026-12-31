# Latest official Ubuntu 24.04 LTS (Noble) AMI from Canonical
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"]

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

resource "aws_key_pair" "kubepilot" {
  key_name   = "${var.project_name}-key"
  public_key = var.ssh_public_key

  tags = {
    Name = "${var.project_name}-key"
  }
}

# EC2 t3.small in the PUBLIC subnet with 2 GB persistent swap (t2.micro will OOM with k3s).
# Phase 9 user_data sets up swap + basic client tools only; Phase 10 adds k3s installation.
resource "aws_instance" "k3s" {
  ami                         = data.aws_ami.ubuntu.id
  instance_type               = var.ec2_instance_type
  subnet_id                   = aws_subnet.public.id
  vpc_security_group_ids      = [aws_security_group.ec2.id]
  associate_public_ip_address = true
  key_name                    = aws_key_pair.kubepilot.key_name
  iam_instance_profile        = aws_iam_instance_profile.ec2.name
  user_data_replace_on_change = true

  metadata_options {
    http_tokens                 = "required" # enforce IMDSv2
    http_put_response_hop_limit = 2          # allows pods inside k3s later if needed
  }

  root_block_device {
    volume_type           = "gp3"
    volume_size           = 20
    encrypted             = true
    delete_on_termination = true
  }

  user_data = <<-EOF
    #!/usr/bin/env bash
    set -euxo pipefail

    # 2 GB persistent swapfile (prevents OOM pressure when k3s + app pods run on t3.small)
    if [ ! -f /swapfile ]; then
      fallocate -l 2G /swapfile
      chmod 600 /swapfile
      mkswap /swapfile
      swapon /swapfile
      echo '/swapfile none swap sw 0 0' >> /etc/fstab
    fi

    # Minimal diagnostic tools (mysql-client to verify private RDS connectivity from EC2)
    export DEBIAN_FRONTEND=noninteractive
    apt-get update -y
    apt-get install -y mysql-client netcat-openbsd curl jq
  EOF

  tags = {
    Name = "${var.project_name}-k3s-node"
  }
}
