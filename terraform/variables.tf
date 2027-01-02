variable "aws_region" {
  description = "AWS region for all KubePilot AI resources"
  type        = string
  default     = "ap-south-1"
}

variable "project_name" {
  description = "Short prefix for resource names and tags"
  type        = string
  default     = "kubepilot"
}

variable "environment" {
  description = "Environment label"
  type        = string
  default     = "dev"
}

variable "vpc_cidr" {
  description = "CIDR block for the VPC (/16 = 65,536 IPs)"
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidr" {
  description = "Public subnet CIDR (hosts the single EC2 k3s node)"
  type        = string
  default     = "10.0.1.0/24"
}

variable "private_subnet_cidrs" {
  description = "Two private subnet CIDRs across two AZs (required for RDS DB subnet group)"
  type        = list(string)
  default     = ["10.0.11.0/24", "10.0.12.0/24"]

  validation {
    condition     = length(var.private_subnet_cidrs) == 2
    error_message = "RDS requires private subnets in at least two Availability Zones."
  }
}

variable "my_ip_cidr" {
  description = "Your own public IP in /32 CIDR notation for SSH (NEVER use 0.0.0.0/0!)"
  type        = string

  validation {
    condition     = can(cidrhost(var.my_ip_cidr, 0)) && endswith(var.my_ip_cidr, "/32") && var.my_ip_cidr != "0.0.0.0/0"
    error_message = "my_ip_cidr must be a single /32 IPv4 CIDR (e.g. 203.0.113.10/32), never 0.0.0.0/0."
  }
}

variable "ec2_instance_type" {
  description = "EC2 instance type (t3.small minimum - t2.micro will OOM with k3s)"
  type        = string
  default     = "t3.small"
}

variable "ssh_public_key" {
  description = "SSH public key material for logging into EC2 (private key stays local outside repo)"
  type        = string
}

variable "rds_instance_class" {
  description = "RDS MySQL instance class"
  type        = string
  default     = "db.t3.micro"
}

variable "rds_engine_version" {
  description = "RDS MySQL engine version (matches local Docker/Compose MySQL 8.4)"
  type        = string
  default     = "8.4.13"
}

variable "db_name" {
  description = "MySQL database name"
  type        = string
  default     = "kubepilot"
}

variable "db_username" {
  description = "MySQL master username"
  type        = string
  default     = "kubepilot"
}

variable "github_repository" {
  description = "GitHub repository (owner/name) whose workflows may assume the AWS deploy role via OIDC"
  type        = string
  default     = "kartikeysingh69/kubepilot-ai"
}

variable "github_branch" {
  description = "Only workflow runs on this branch are trusted by the GitHub OIDC role (keep it main)"
  type        = string
  default     = "main"
}

variable "github_oidc_subject" {
  description = "Exact immutable GitHub OIDC sub claim (embeds numeric owner/repo IDs; verified in CloudTrail)"
  type        = string
  default     = "repo:kartikeysingh69@299786174/kubepilot-ai@1513494822:ref:refs/heads/main"
}

variable "db_password" {
  description = "MySQL master password (passed via gitignored terraform.tfvars or TF_VAR_db_password, NEVER in Git)"
  type        = string
  sensitive   = true

  validation {
    condition     = length(var.db_password) >= 12
    error_message = "db_password must be at least 12 characters."
  }
}
