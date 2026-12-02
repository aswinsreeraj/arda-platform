data "aws_availability_zones" "available" {
  count = var.enable_aws ? 1 : 0
  state = "available"
}

data "aws_ami" "ubuntu_x86_64" {
  count       = var.enable_aws ? 1 : 0
  most_recent = true
  owners      = ["099720109477"] # Canonical

  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }

  filter {
    name   = "virtualization-type"
    values = ["hvm"]
  }
}

resource "aws_vpc" "arda" {
  count                = var.enable_aws ? 1 : 0
  cidr_block           = var.aws_vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = {
    Name = "${var.cluster_name}-vpc"
  }
}

resource "aws_internet_gateway" "arda" {
  count  = var.enable_aws ? 1 : 0
  vpc_id = aws_vpc.arda[0].id

  tags = {
    Name = "${var.cluster_name}-igw"
  }
}

resource "aws_subnet" "public_a" {
  count                   = var.enable_aws ? 1 : 0
  vpc_id                  = aws_vpc.arda[0].id
  cidr_block              = cidrsubnet(var.aws_vpc_cidr, 8, 1)
  availability_zone       = data.aws_availability_zones.available[0].names[0]
  map_public_ip_on_launch = true

  tags = {
    Name = "${var.cluster_name}-public-a"
  }
}

resource "aws_subnet" "public_b" {
  count                   = var.enable_aws ? 1 : 0
  vpc_id                  = aws_vpc.arda[0].id
  cidr_block              = cidrsubnet(var.aws_vpc_cidr, 8, 2)
  availability_zone       = data.aws_availability_zones.available[0].names[1]
  map_public_ip_on_launch = true

  tags = {
    Name = "${var.cluster_name}-public-b"
  }
}

resource "aws_subnet" "rds_private_a" {
  count             = var.enable_aws && var.enable_rds_temporal ? 1 : 0
  vpc_id            = aws_vpc.arda[0].id
  cidr_block        = cidrsubnet(var.aws_vpc_cidr, 8, 10)
  availability_zone = data.aws_availability_zones.available[0].names[0]

  tags = {
    Name = "${var.cluster_name}-rds-private-a"
  }
}

resource "aws_subnet" "rds_private_b" {
  count             = var.enable_aws && var.enable_rds_temporal ? 1 : 0
  vpc_id            = aws_vpc.arda[0].id
  cidr_block        = cidrsubnet(var.aws_vpc_cidr, 8, 11)
  availability_zone = data.aws_availability_zones.available[0].names[1]

  tags = {
    Name = "${var.cluster_name}-rds-private-b"
  }
}

resource "aws_route_table" "public" {
  count  = var.enable_aws ? 1 : 0
  vpc_id = aws_vpc.arda[0].id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.arda[0].id
  }

  tags = {
    Name = "${var.cluster_name}-public-rt"
  }
}

resource "aws_route_table_association" "public_a" {
  count          = var.enable_aws ? 1 : 0
  subnet_id      = aws_subnet.public_a[0].id
  route_table_id = aws_route_table.public[0].id
}

resource "aws_route_table_association" "public_b" {
  count          = var.enable_aws ? 1 : 0
  subnet_id      = aws_subnet.public_b[0].id
  route_table_id = aws_route_table.public[0].id
}

resource "aws_security_group" "k3s_nodes" {
  count       = var.enable_aws ? 1 : 0
  name        = "${var.cluster_name}-nodes-sg"
  description = "WireGuard mesh, restricted SSH, and Traefik HTTP/HTTPS ingress (K3s API stays private on wg0)."
  vpc_id      = aws_vpc.arda[0].id

  ingress {
    description = "SSH from trusted admin CIDR"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.admin_cidr]
  }

  ingress {
    description = "WireGuard encrypted mesh"
    from_port   = var.wireguard_port
    to_port     = var.wireguard_port
    protocol    = "udp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "Public HTTP for Traefik ingress / ACME HTTP-01"
    from_port   = 80
    to_port     = 80
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "Public HTTPS for Traefik ingress"
    from_port   = 443
    to_port     = 443
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
    description = "Allow all intra-VPC node traffic"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    self        = true
  }

  egress {
    description = "Outbound traffic (Neon, GHCR, apt, WireGuard peers)"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = {
    Name = "${var.cluster_name}-nodes-sg"
  }
}

resource "aws_key_pair" "arda" {
  count      = var.enable_aws ? 1 : 0
  key_name   = "${var.cluster_name}-key"
  public_key = var.ssh_public_key
}

resource "aws_instance" "k3s_server" {
  count                       = var.enable_aws ? 1 : 0
  ami                         = data.aws_ami.ubuntu_x86_64[0].id
  instance_type               = var.aws_server_instance_type
  subnet_id                   = aws_subnet.public_a[0].id
  vpc_security_group_ids      = [aws_security_group.k3s_nodes[0].id]
  key_name                    = aws_key_pair.arda[0].key_name
  associate_public_ip_address = true

  root_block_device {
    volume_size = var.aws_root_volume_gb
    volume_type = "gp3"
    encrypted   = true
  }

  metadata_options {
    http_tokens = "required" # Enforce IMDSv2
  }

  tags = {
    Name = "${var.cluster_name}-aws-server"
    Role = "k3s-server"
  }
}

resource "aws_instance" "k3s_worker" {
  count                       = var.enable_aws ? 1 : 0
  ami                         = data.aws_ami.ubuntu_x86_64[0].id
  instance_type               = var.aws_worker_instance_type
  subnet_id                   = aws_subnet.public_a[0].id
  vpc_security_group_ids      = [aws_security_group.k3s_nodes[0].id]
  key_name                    = aws_key_pair.arda[0].key_name
  associate_public_ip_address = true

  root_block_device {
    volume_size = var.aws_root_volume_gb
    volume_type = "gp3"
    encrypted   = true
  }

  metadata_options {
    http_tokens = "required" # Enforce IMDSv2
  }

  tags = {
    Name = "${var.cluster_name}-aws-worker"
    Role = "k3s-worker-core"
  }
}

# --- Dedicated AWS RDS PostgreSQL Free Tier for Temporal Persistence ---
resource "aws_db_subnet_group" "temporal" {
  count      = var.enable_aws && var.enable_rds_temporal ? 1 : 0
  name       = "${var.cluster_name}-temporal-db-subnets"
  subnet_ids = [aws_subnet.rds_private_a[0].id, aws_subnet.rds_private_b[0].id]

  tags = {
    Name = "${var.cluster_name}-temporal-db-subnets"
  }
}

resource "aws_db_parameter_group" "temporal" {
  count  = var.enable_aws && var.enable_rds_temporal ? 1 : 0
  name   = "${var.cluster_name}-temporal-pg16"
  family = "postgres16"

  parameter {
    name  = "rds.force_ssl"
    value = "1"
  }
}

resource "aws_security_group" "rds_temporal" {
  count       = var.enable_aws && var.enable_rds_temporal ? 1 : 0
  name        = "${var.cluster_name}-temporal-rds-sg"
  description = "Private PostgreSQL access strictly from AWS K3s cluster nodes."
  vpc_id      = aws_vpc.arda[0].id

  ingress {
    description     = "PostgreSQL from AWS K3s nodes only"
    from_port       = 5432
    to_port         = 5432
    protocol        = "tcp"
    security_groups = [aws_security_group.k3s_nodes[0].id]
  }

  tags = {
    Name = "${var.cluster_name}-temporal-rds-sg"
  }
}

resource "aws_db_instance" "temporal" {
  count                   = var.enable_aws && var.enable_rds_temporal ? 1 : 0
  identifier              = "${var.cluster_name}-temporal"
  engine                  = "postgres"
  engine_version          = var.rds_engine_version
  instance_class          = var.rds_instance_class
  allocated_storage       = var.rds_allocated_storage_gb
  storage_type            = "gp2"
  storage_encrypted       = true
  db_name                 = var.rds_db_name
  username                = var.rds_master_username
  password                = var.rds_master_password
  db_subnet_group_name    = aws_db_subnet_group.temporal[0].name
  vpc_security_group_ids  = [aws_security_group.rds_temporal[0].id]
  parameter_group_name    = aws_db_parameter_group.temporal[0].name
  publicly_accessible     = false
  multi_az                = false
  backup_retention_period = 1
  skip_final_snapshot     = true
  deletion_protection     = false

  lifecycle {
    precondition {
      condition     = length(var.rds_master_password) >= 12
      error_message = "rds_master_password must be at least 12 characters when enable_rds_temporal=true."
    }
  }

  tags = {
    Name = "${var.cluster_name}-temporal-rds"
  }
}
