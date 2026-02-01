# ✅ Configuration PRODUCTION recommandée
# module "orders_rds" {
#   skip_final_snapshot          = false
#   final_snapshot_identifier    = "orders-final-${formatdate("YYYY-MM-DD-hhmm", timestamp())}"
#   apply_immediately            = false  # Utilise la fenêtre de maintenance
#   instance_class               = "db.r6g.xlarge"  # Instance plus performante
#   backup_retention_period      = 30     # Garde 30 jours de backups
#   preferred_backup_window      = "03:00-04:00"
#   preferred_maintenance_window = "sun:04:00-sun:05:00"
#   deletion_protection          = true   # Empêche la suppression accidentelle
# }

module "orders_rds" {
  source  = "terraform-aws-modules/rds-aurora/aws"
  version = "7.7.1"

  name           = "${var.environment_name}-orders"
  engine         = "aurora-postgresql"
  engine_version = "15.10"
  instance_class = "db.t3.medium"

  instances = {
    one = {}
  }

  vpc_id  = var.vpc_id
  subnets = var.subnet_ids

  allowed_security_groups = concat(var.allowed_security_group_ids, [var.orders_security_group_id])

  master_password        = random_string.orders_db_master.result // we choose to not create a random password so we had to write something on master_password, otherwise if "create_random_password = true then master_password = null"
  create_random_password = false
  database_name          = "orders"
  storage_encrypted      = true // Encrypted with AWS KMS, automatic snapshots are encrypted, read replicas too
  apply_immediately      = true // In production its better to use it with "false" because true will apply changes now, can cause reloading and downtime on production
  skip_final_snapshot    = true // NORMALLY its "false" in production and it would be -> so that when someone does tf destroy, a final snap is created automatically before suppression
#   skip_final_snapshot    = false
#   final_snapshot_identifier = "${var.environment_name}-orders-final-snapshot-${timestamp()}"

  create_db_parameter_group = true
  db_parameter_group_name   = "${var.environment_name}-orders"
  db_parameter_group_family = "aurora-postgresql15"

  create_db_cluster_parameter_group = true
  db_cluster_parameter_group_name   = "${var.environment_name}-orders"
  db_cluster_parameter_group_family = "aurora-postgresql15"

  tags = var.tags
}

resource "random_string" "orders_db_master" {
  length = 10
  special = false
}
