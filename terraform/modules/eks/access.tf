# Who may use kubectl on the cluster.
#
# EKS checks two things on every kubectl request: "who are you in AWS IAM?"
# and "does that IAM identity have an access entry on this cluster?". An
# access entry maps an IAM role to Kubernetes permissions. Here we give each
# role listed in var.admin_role_arns full cluster-admin rights.
#
# (The GitHub Actions role that creates the cluster is made admin
# automatically; see bootstrap_cluster_creator_admin_permissions in cluster.tf.)

resource "aws_eks_access_entry" "admin" {
  for_each = toset(var.admin_role_arns)

  cluster_name  = aws_eks_cluster.this.name
  principal_arn = each.value
  type          = "STANDARD"
  tags          = var.tags
}

resource "aws_eks_access_policy_association" "admin" {
  for_each = toset(var.admin_role_arns)

  cluster_name  = aws_eks_cluster.this.name
  principal_arn = each.value
  policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"

  access_scope {
    type = "cluster" # every namespace, not just some
  }

  depends_on = [aws_eks_access_entry.admin]
}
