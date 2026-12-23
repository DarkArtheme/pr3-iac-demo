# ИСПОЛЬЗУЕТСЯ ТОЛЬКО ДЛЯ ОБУЧЕНИЯ - НЕ ИСПОЛЬЗУЙТЕ В PRODUCTION

provider "aws" {
  region = var.aws_region

  # УЯЗВИМОСТЬ: Хардкод секретов
  access_key = "AKIAIOSFODNN7EXAMPLE"
  secret_key = "wJalrXUtnFEMI/K7MDENG/bPxRfiCYEXAMPLEKEY"

  # Для terraform plan без реального аккаунта AWS (методичка §3.2.2)
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true
}

# УЯЗВИМОСТЬ: Публичный S3 бакет без шифрования и версионирования
resource "aws_s3_bucket" "public_bucket" {
  bucket = "${var.project_name}-public-bucket"
  acl    = "public-read"

  tags = {
    Name        = "${var.project_name}-public-bucket"
    Environment = var.environment
  }
}

# УЯЗВИМОСТЬ: EC2 инстанс с открытым портом SSH
resource "aws_security_group" "web_sg" {
  name        = "${var.project_name}-web-sg"
  description = "Security group for web servers"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "SSH from anywhere"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "HTTP from anywhere"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name        = "${var.project_name}-web-sg"
    Environment = var.environment
  }
}

# УЯЗВИМОСТЬ: Избыточные права IAM
resource "aws_iam_policy" "admin_policy" {
  name        = "${var.project_name}-admin-policy"
  description = "Administrative policy with wildcard permissions"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action   = "*"
        Effect   = "Allow"
        Resource = "*"
      }
    ]
  })

  tags = {
    Environment = var.environment
  }
}

# VPC (безопасная часть конфигурации)
resource "aws_vpc" "main" {
  cidr_block = "10.0.0.0/16"

  tags = {
    Name        = "${var.project_name}-vpc"
    Environment = var.environment
  }
}
