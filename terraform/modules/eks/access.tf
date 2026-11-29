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

# ---------- read-only access for the GitHub plan role ----------
#
# Once Argo CD is installed with Helm, every "terraform plan" (on pull requests
# too) has to ask the cluster "what is currently installed?". Helm keeps that
# record as Secrets in the argocd namespace. The plan role is read-only in AWS,
# so here it gets read-only access in Kubernetes as well, limited to the
# namespaces listed in var.plan_role_namespaces. It can't change anything.

resource "aws_eks_access_entry" "plan" {
  count = var.plan_role_arn == null ? 0 : 1

  cluster_name  = aws_eks_cluster.this.name
  principal_arn = var.plan_role_arn
  type          = "STANDARD"
  tags          = var.tags
}

resource "aws_eks_access_policy_association" "plan" {
  count = var.plan_role_arn == null ? 0 : 1

  cluster_name  = aws_eks_cluster.this.name
  principal_arn = var.plan_role_arn
  # View everything, including Secrets (Helm's records are Secrets), but only
  # in the namespaces below.
  policy_arn = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSAdminViewPolicy"

  access_scope {
    type       = "namespace"
    namespaces = var.plan_role_namespaces
  }

  depends_on = [aws_eks_access_entry.plan]
}
