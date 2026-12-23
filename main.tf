# УЧЕБНЫЙ ПЛАН. Перед развёртыванием проверить доставку журналов и доступ по HTTP.

provider "aws" {
  region = var.aws_region

  # ИСПРАВЛЕНО (CKV_AWS_41): ключей в коде нет. Провайдер берёт их из переменных
  # окружения AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY, профиля ~/.aws или aws-vault

  # Для terraform plan без реального аккаунта AWS (учебный стенд)
  skip_credentials_validation = true
  skip_metadata_api_check     = true
  skip_requesting_account_id  = true
}

# ---------------------------------------------------------------------------
# S3: основной бакет
# ---------------------------------------------------------------------------

# ИСПРАВЛЕНО (CKV_AWS_20): вместо acl = "public-read" ACL не задаётся совсем.
# Новые бакеты AWS создаёт с отключёнными ACL (BucketOwnerEnforced), доступ — только через политики IAM
resource "aws_s3_bucket" "secure_bucket" {
  # checkov:skip=CKV_AWS_145: Для учебных данных разрешено SSE-S3, отдельное управление ключом не требуется
  # checkov:skip=CKV_AWS_144: Репликация в другой регион не требуется (нет требований к DR)
  # checkov:skip=CKV2_AWS_62: Уведомления о событиях бакета никто не обрабатывает
  bucket = "${var.project_name}-secure-bucket"

  tags = {
    Name        = "${var.project_name}-secure-bucket"
    Environment = var.environment
  }
}

# ИСПРАВЛЕНО (CKV2_AWS_6): блокировка любого публичного доступа на уровне бакета
resource "aws_s3_bucket_public_access_block" "secure_bucket" {
  bucket                  = aws_s3_bucket.secure_bucket.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

# ИСПРАВЛЕНО (CKV_AWS_21): версионирование — защита от удаления и перезаписи объектов
resource "aws_s3_bucket_versioning" "secure_bucket" {
  bucket = aws_s3_bucket.secure_bucket.id

  versioning_configuration {
    status = "Enabled"
  }
}

# ИСПРАВЛЕНО (CKV_AWS_19): шифрование всех объектов на стороне сервера
resource "aws_s3_bucket_server_side_encryption_configuration" "secure_bucket" {
  bucket = aws_s3_bucket.secure_bucket.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# ИСПРАВЛЕНО (CKV_AWS_18): задан адрес журнала. Перед запуском нужна политика записи для службы доставки S3.
resource "aws_s3_bucket_logging" "secure_bucket" {
  bucket        = aws_s3_bucket.secure_bucket.id
  target_bucket = aws_s3_bucket.log_bucket.id
  target_prefix = "s3-access/"
}

# ИСПРАВЛЕНО (CKV2_AWS_61): старые версии объектов удаляются через 90 дней
resource "aws_s3_bucket_lifecycle_configuration" "secure_bucket" {
  bucket = aws_s3_bucket.secure_bucket.id

  rule {
    id     = "expire-old-versions"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days = 90
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

# ---------------------------------------------------------------------------
# S3: бакет для логов (в методичке на него ссылается logging, но сам ресурс не описан)
# ---------------------------------------------------------------------------

resource "aws_s3_bucket" "log_bucket" {
  # checkov:skip=CKV_AWS_145: Для бакета учебных журналов выбрана SSE-S3, отдельный ключ KMS не задан
  # checkov:skip=CKV_AWS_144: Репликация логов в другой регион не требуется
  # checkov:skip=CKV2_AWS_62: Уведомления о событиях для бакета логов не нужны
  bucket = "${var.project_name}-log-bucket"

  tags = {
    Name        = "${var.project_name}-log-bucket"
    Environment = var.environment
  }
}

resource "aws_s3_bucket_public_access_block" "log_bucket" {
  bucket                  = aws_s3_bucket.log_bucket.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_versioning" "log_bucket" {
  bucket = aws_s3_bucket.log_bucket.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "log_bucket" {
  bucket = aws_s3_bucket.log_bucket.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

# Логи хранятся 365 дней, затем удаляются
resource "aws_s3_bucket_lifecycle_configuration" "log_bucket" {
  bucket = aws_s3_bucket.log_bucket.id

  rule {
    id     = "expire-logs"
    status = "Enabled"

    filter {}

    expiration {
      days = 365
    }

    noncurrent_version_expiration {
      noncurrent_days = 30
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }
}

# ---------------------------------------------------------------------------
# Сеть
# ---------------------------------------------------------------------------

resource "aws_security_group" "web_sg" {
  # checkov:skip=CKV_AWS_260: Порт 80 оставлен для будущего перенаправления на HTTPS. В плане нет сервера.
  # checkov:skip=CKV2_AWS_5: Группа создаётся заранее для веб-серверов, сами инстансы в учебный проект не входят
  name        = "${var.project_name}-web-sg"
  description = "Security group for web servers"
  vpc_id      = aws_vpc.main.id

  # ИСПРАВЛЕНО (CKV_AWS_24): SSH только из внутренней сети (VPN, bastion host), а не из интернета
  ingress {
    description = "SSH from internal network"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/16"]
  }

  ingress {
    description = "HTTP from anywhere"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "HTTPS from anywhere"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  # ИСПРАВЛЕНО (CKV_AWS_382, CKV_AWS_23): исходящий TCP только на порт 443, у правила есть описание
  egress {
    description = "HTTPS to anywhere (updates, AWS API)"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name        = "${var.project_name}-web-sg"
    Environment = var.environment
  }
}

resource "aws_vpc" "main" {
  cidr_block = "10.0.0.0/16"

  tags = {
    Name        = "${var.project_name}-vpc"
    Environment = var.environment
  }
}

# ИСПРАВЛЕНО (CKV2_AWS_12): группа безопасности VPC по умолчанию без правил запрещает весь трафик
resource "aws_default_security_group" "default" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name        = "${var.project_name}-default-sg"
    Environment = var.environment
  }
}

# ИСПРАВЛЕНО (CKV2_AWS_11): журнал сетевого трафика VPC пишется в бакет логов
resource "aws_flow_log" "main" {
  vpc_id               = aws_vpc.main.id
  traffic_type         = "ALL"
  log_destination_type = "s3"
  log_destination      = "${aws_s3_bucket.log_bucket.arn}/vpc-flow-logs/"

  tags = {
    Name        = "${var.project_name}-vpc-flow-log"
    Environment = var.environment
  }
}

# ---------------------------------------------------------------------------
# IAM
# ---------------------------------------------------------------------------

# ИСПРАВЛЕНО (CKV_AWS_62, CKV_AWS_63, CKV_AWS_355, CKV_AWS_286–290, CKV2_AWS_40):
# вместо Action = "*" на Resource = "*" — минимальные права на один бакет
resource "aws_iam_policy" "app_policy" {
  name        = "${var.project_name}-app-policy"
  description = "Application policy with least privilege"

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject"
        ]
        Resource = "${aws_s3_bucket.secure_bucket.arn}/*"
      },
      {
        Effect = "Allow"
        Action = [
          "s3:ListBucket"
        ]
        Resource = aws_s3_bucket.secure_bucket.arn
      }
    ]
  })

  tags = {
    Environment = var.environment
  }
}
