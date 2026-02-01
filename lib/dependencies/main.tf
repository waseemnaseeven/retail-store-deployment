# Recupere la region AWS ou tf s'exec actuellement donc pas besoin de coder en dur la region et s'adapte automatiquement selon ou tu deploies
data "aws_region" "current" {}

# Recupere les infos du compte AWS utilise, contient : account_id, arn, user_id 
data "aws_caller_identity" "current" {}

# Recupere la partition AWS pour les regions speciales, habituellement on aura "aws" mais specialement on pourrait avoir "aws-cn" (Chine), "aws-us-gov" (GovCloud)
data "aws_partition" "current" {}

locals {
  aws_account_id = data.aws_caller_identity.current.account_id
  aws_region     = data.aws_region.current.id
  aws_partition  = data.aws_partition.current.id
}