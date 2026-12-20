terraform {
  required_version = ">= 1.5"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

provider "aws" {
  region = var.region
  default_tags {
    tags = {
      project = "orders"
    }
  }
}

locals {
  common_tags = {
    owner = "platform"
  }
}

data "aws_ami" "linux" {
  most_recent = true
  owners      = ["amazon"]
  filter {
    name   = "name"
    values = ["al2023-ami-*-x86_64"]
  }
}

module "network" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 5.0"
  name    = "orders"
  cidr    = "10.20.0.0/16"
}

# Two API servers. The root disk is gp2 on purpose.
resource "aws_instance" "api" {
  count         = 2
  ami           = data.aws_ami.linux.id
  instance_type = var.api_size
  subnet_id     = module.network.private_subnets[0]
  tags          = merge(local.common_tags, { Name = "orders-api" })

  root_block_device {
    volume_type = "gp2"
    volume_size = 100
  }
}

# No type is named, so AWS creates gp2. No owner tag either.
resource "aws_ebs_volume" "exports" {
  availability_zone = "ap-south-1a"
  size              = 400

  tags = {
    Name = "orders-exports"
  }
}

resource "aws_volume_attachment" "exports" {
  device_name = "/dev/sdh"
  volume_id   = aws_ebs_volume.exports.id
  instance_id = aws_instance.api[0].id
}

# The type comes from a variable without a default: the check cannot know it.
resource "aws_ebs_volume" "worker" {
  availability_zone = "ap-south-1a"
  type              = var.worker_disk_type
  size              = 50
  tags              = local.common_tags
}

resource "aws_db_instance" "orders" {
  identifier        = "orders"
  engine            = "postgres"
  instance_class    = "db.t3.medium"
  allocated_storage = 50
  storage_type      = "gp3"
  multi_az          = true
  username          = "orders"
  password          = var.db_password
  tags              = local.common_tags
}

# 1024 MB and an old runtime.
resource "aws_lambda_function" "resize" {
  function_name = "orders-resize"
  runtime       = "python3.9"
  handler       = "app.handler"
  memory_size   = 1024
  timeout       = 60
  filename      = "build/resize.zip"
  role          = aws_iam_role.functions.arn
}

resource "aws_lambda_function" "notify" {
  function_name = "orders-notify"
  runtime       = "python3.13"
  handler       = "app.handler"
  architectures = ["arm64"]
  memory_size   = 256
  filename      = "build/notify.zip"
  role          = aws_iam_role.functions.arn
}

resource "aws_iam_role" "functions" {
  name = "orders-functions"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

# Provisioned capacity, no point-in-time recovery.
resource "aws_dynamodb_table" "carts" {
  name           = "orders-carts"
  hash_key       = "id"
  read_capacity  = 20
  write_capacity = 10

  attribute {
    name = "id"
    type = "S"
  }
}

resource "aws_dynamodb_table" "sessions" {
  name         = "orders-sessions"
  hash_key     = "id"
  billing_mode = "PAY_PER_REQUEST"

  attribute {
    name = "id"
    type = "S"
  }

  point_in_time_recovery {
    enabled = true
  }
  tags = local.common_tags
}

resource "aws_s3_bucket" "uploads" {
  bucket_prefix = "orders-uploads-"
}

resource "aws_s3_bucket_versioning" "uploads" {
  bucket = aws_s3_bucket.uploads.id
  versioning_configuration {
    status = "Enabled"
  }
}

# No versioning and no lifecycle rule.
resource "aws_s3_bucket" "logs" {
  bucket_prefix = "orders-logs-"
}

resource "aws_eip" "nat" {
  domain = "vpc"
}

# Nothing uses this address.
resource "aws_eip" "spare" {
  domain = "vpc"
}

resource "aws_nat_gateway" "main" {
  allocation_id = aws_eip.nat.id
  subnet_id     = module.network.public_subnets[0]
}

resource "aws_lb" "web" {
  name               = "orders-web"
  load_balancer_type = "application"
  subnets            = module.network.public_subnets
}

resource "aws_s3_bucket_versioning" "logs" {
  bucket = aws_s3_bucket.logs.id
  versioning_configuration {
    status = "Enabled"
  }
}

# New in this change: a search service.
resource "aws_instance" "search" {
  ami           = data.aws_ami.linux.id
  instance_type = "m5.2xlarge"
  subnet_id     = module.network.private_subnets[0]
  tags          = merge(local.common_tags, { Name = "orders-search" })

  root_block_device {
    volume_type = "gp2"
    volume_size = 300
  }
}

resource "aws_lambda_function" "indexer" {
  function_name = "orders-indexer"
  runtime       = "python3.13"
  handler       = "app.handler"
  memory_size   = 2048
  timeout       = 300
  filename      = "build/indexer.zip"
  role          = aws_iam_role.functions.arn
}

resource "aws_ebs_volume" "search_index" {
  availability_zone = "ap-south-1a"
  type              = "gp3"
  size              = 500
  tags              = local.common_tags
}
