data "aws_caller_identity" "current" {}

# Donne accès admin à ton utilisateur IAM
resource "aws_eks_access_entry" "admin" {
  cluster_name  = module.retail_app_eks.eks_cluster_id
  principal_arn = data.aws_caller_identity.current.arn
  type          = "STANDARD"
}

resource "aws_eks_access_policy_association" "admin" {
  cluster_name  = module.retail_app_eks.eks_cluster_id
  principal_arn = data.aws_caller_identity.current.arn
  policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"

  access_scope {
    type = "cluster"
  }

  depends_on = [aws_eks_access_entry.admin]
}