resource "aws_secretsmanager_secret" "cart_redis" {
  name        = "project-bedrock/cart-redis"
  description = "Cart service Redis connection string (host:port)"

  # Delete immediately on destroy, so the same name can be reused on the next apply.
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "cart_redis" {
  secret_id     = aws_secretsmanager_secret.cart_redis.id
  secret_string = "${aws_elasticache_cluster.cart.cache_nodes[0].address}:6379"
}
