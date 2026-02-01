
# # ✅ Configuration PRODUCTION recommandée
# resource "aws_mq_broker" "mq" {
#   # Haute disponibilité : 2 brokers dans 2 AZ différentes
#   deployment_mode    = "ACTIVE_STANDBY_MULTI_AZ"
#   host_instance_type = "mq.m5.large"  # 2 vCPU, 8 GB RAM
#   subnet_ids         = [var.subnet_ids[0], var.subnet_ids[1]]
  
#   # Contrôle des changements
#   apply_immediately          = false  # Utilise la fenêtre de maintenance
#   auto_minor_version_upgrade = false  # Contrôle manuel
  
#   # Logging complet
#   logs {
#     general = true
#     audit   = true
#   }
  
#   # Chiffrement avec clé KMS dédiée
#   encryption_options {
#     use_aws_owned_key = false
#     kms_key_id        = aws_kms_key.mq.id
#   }
  
#   # Fenêtre de maintenance définie
#   maintenance_window_start_time {
#     day_of_week = "SUNDAY"
#     time_of_day = "03:00"
#     time_zone   = "UTC"
#   }
  
#   # Utilisateurs multiples avec droits différents
#   user {
#     username       = "admin"
#     password       = random_password.mq_admin.result
#     console_access = true
#   }
  
#   user {
#     username       = "orders_app"
#     password       = random_password.mq_orders_app.result
#     console_access = false
#     groups         = ["orders_group"]
#   }
  
#   tags = merge(var.tags, {
#     Environment = var.environment_name
#     Compliance  = "PCI-DSS"
#     Backup      = "Required"
#   })
# }

# # Protection contre suppression accidentelle
# resource "aws_mq_broker" "mq" {
#   # ... config ci-dessus ...
  
#   lifecycle {
#     prevent_destroy = true  # ✅ Terraform refuse de détruire
#   }
# }

locals {
  mq_default_user            = "default_mq_user"
  allowed_security_group_ids = concat(var.allowed_security_group_ids, [var.orders_security_group_id])
}

resource "random_password" "mq_password" {
  length           = 16
  special          = true
  override_special = "!#$%&*()-_+{}<>?" // liste explicite des caracteres speciaux autorisés
}

resource "aws_mq_broker" "mq" {
  broker_name = "${var.environment_name}-orders-broker"

  engine_type                = "RabbitMQ"
  engine_version             = "3.13"
  host_instance_type         = "mq.t3.micro"
  deployment_mode            = "SINGLE_INSTANCE"
  subnet_ids                 = [var.subnet_ids[0]]
  security_groups            = [aws_security_group.mq.id]
  apply_immediately          = true
  publicly_accessible        = false
  auto_minor_version_upgrade = true

  user {
    username = local.mq_default_user
    password = random_password.mq_password.result
  }

  tags = var.tags
}

resource "aws_security_group" "mq" {
  name        = "${var.environment_name}-orders-broker"
  vpc_id      = var.vpc_id
  description = "Secure traffic to Rabbit MQ"

  tags = merge(var.tags, { Name = "${var.environment_name}-orders-broker" })

  lifecycle {
    create_before_destroy = true // Evite les interruptions lors des updates, sans ca, tf destroy l'ancien SG d'abord causant une panne.
  }
}

resource "aws_security_group_rule" "mq" {
  count = length(local.allowed_security_group_ids)

  type              = "ingress"
  from_port         = 5671
  to_port           = 5671
  protocol          = "tcp"
  security_group_id = aws_security_group.mq.id

  source_security_group_id = local.allowed_security_group_ids[count.index]
}