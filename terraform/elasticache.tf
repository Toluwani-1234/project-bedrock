resource "aws_elasticache_subnet_group" "cart" {
  name       = "bedrock-cache-subnets"
  subnet_ids = aws_subnet.private[*].id
}

# No egress block: Terraform removes the default allow-all egress rule,
# so the only rule is inbound 6379 from inside the VPC.
resource "aws_security_group" "cache" {
  name        = "bedrock-cache-sg"
  description = "Redis access from inside the VPC only"
  vpc_id      = aws_vpc.main.id

  ingress {
    description = "Redis from the VPC"
    from_port   = 6379
    to_port     = 6379
    protocol    = "tcp"
    cidr_blocks = ["10.0.0.0/16"]
  }

  tags = {
    Name = "bedrock-cache-sg"
  }
}

# port is not set on purpose: AWS defaults to 6379, and the emulator picks a random one.
resource "aws_elasticache_cluster" "cart" {
  cluster_id                 = "bedrock-cart-redis"
  engine                     = "redis"
  node_type                  = "cache.t4g.micro"
  num_cache_nodes            = 1
  subnet_group_name          = aws_elasticache_subnet_group.cart.name
  security_group_ids         = [aws_security_group.cache.id]
  transit_encryption_enabled = false
}
