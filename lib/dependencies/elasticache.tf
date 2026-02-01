module "checkout_elasticache_redis" {
  source  = "cloudposse/elasticache-redis/aws"
  version = "0.53.0"

  name                       = "${var.environment_name}-checkout"
  vpc_id                     = var.vpc_id
  instance_type              = "cache.t3.micro"
  subnets                    = var.subnet_ids
  transit_encryption_enabled = false // ici pas de chiffrement les donnees circulent en clair sur le reseau, mais en production on le placera a TRUE
  tags                       = var.tags

  allowed_security_group_ids = concat(var.allowed_security_group_ids, [var.checkout_security_group_id])
}