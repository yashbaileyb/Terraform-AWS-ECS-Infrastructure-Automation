provider "aws" {
  region = var.aws_region
}

# ------------------- VPC -------------------
resource "aws_vpc" "main" {
  cidr_block = "10.0.0.0/16"
  tags = {
    Name = "assignment-vpc"
  }
}

# ------------------- Subnets -------------------
resource "aws_subnet" "public_subnet" {
  vpc_id     = aws_vpc.main.id
  cidr_block = "10.0.1.0/24"
  map_public_ip_on_launch = true
  availability_zone = "ap-south-1a"
  tags = {
    Name = "public-subnet"
  }
}

resource "aws_subnet" "private_subnet" {
  vpc_id     = aws_vpc.main.id
  cidr_block = "10.0.2.0/24"
  availability_zone = "ap-south-1b"
  tags = {
    Name = "private-subnet"
  }
}

# Additional private subnet in a different AZ to satisfy RDS AZ coverage requirement
resource "aws_subnet" "private_subnet_b" {
  vpc_id     = aws_vpc.main.id
  cidr_block = "10.0.3.0/24"
  availability_zone = "ap-south-1a"
  tags = {
    Name = "private-subnet-b"
  }
}

# ------------------- Internet Gateway -------------------
resource "aws_internet_gateway" "gw" {
  vpc_id = aws_vpc.main.id
  tags = { Name = "assignment-gw" }
}

# ------------------- Route Table -------------------
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.gw.id
  }
}

resource "aws_route_table_association" "public_assoc" {
  subnet_id      = aws_subnet.public_subnet.id
  route_table_id = aws_route_table.public.id
}

# ------------------- Security Group -------------------
resource "aws_security_group" "allow_ssh" {
  vpc_id = aws_vpc.main.id
  name   = "allow_ssh_http"
  description = "Allow SSH and HTTP"

  ingress {
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = ["0.0.0.0/0"]
  }

  ingress {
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
}

# ------------------- EC2 Instance -------------------
resource "aws_instance" "web" {
  ami                    = "ami-02b8269d5e85954ef" # Ubuntu 22.04 (ap-south-1)
  instance_type          = "t2.micro"
  subnet_id              = aws_subnet.public_subnet.id
  vpc_security_group_ids = [aws_security_group.allow_ssh.id]
  associate_public_ip_address = true

  tags = {
    Name = "terraform-web"
  }

  user_data = <<-EOF
              #!/bin/bash
              sudo apt update -y
              sudo apt install apache2 -y
              echo "<h1>Terraform Automated Web Server</h1>" > /var/www/html/index.html
              sudo systemctl start apache2
              EOF
}

# ------------------- RDS Instance -------------------
resource "aws_db_subnet_group" "rds_subnet_group" {
  name       = "assignment-rds-subnet-group"
  # RDS requires subnets across at least 2 Availability Zones
  subnet_ids = [
    aws_subnet.private_subnet.id,
    aws_subnet.private_subnet_b.id,
  ]
}

resource "aws_db_instance" "rds" {
  identifier           = "assignment-rds"
  allocated_storage    = 20
  storage_type         = "gp2"
  engine               = "mysql"
  engine_version       = "8.0"
  instance_class       = "db.t3.micro"
  username             = "admin"
  password             = "Password123!"
  db_subnet_group_name = aws_db_subnet_group.rds_subnet_group.name
  vpc_security_group_ids = [aws_security_group.allow_ssh.id]
  skip_final_snapshot  = true
  publicly_accessible  = false
  multi_az             = false
  tags = { Name = "assignment-rds" }
}
