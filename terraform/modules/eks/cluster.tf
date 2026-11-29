# The EKS control plane: the Kubernetes "brain" (API server, etcd, scheduler)
# that AWS runs and patches for us. We never see its servers. It costs a flat
# USD 0.10 an hour while it exists, whether or not anything runs on it, which
# is why the dev environment can switch the whole cluster off.

# ---------- IAM role the control plane uses ----------

# EKS needs permission to create network interfaces in our subnets and to
# describe EC2 resources. It gets that by assuming this role.
data "aws_iam_policy_document" "cluster_assume" {
  statement {
    actions = ["sts:AssumeRole", "sts:TagSession"]
    principals {
      type        = "Service"
      identifiers = ["eks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "cluster" {
  name               = "${var.cluster_name}-cluster"
  description        = "Assumed by the EKS control plane of ${var.cluster_name}"
  assume_role_policy = data.aws_iam_policy_document.cluster_assume.json
  tags               = var.tags
}

resource "aws_iam_role_policy_attachment" "cluster" {
  role       = aws_iam_role.cluster.name
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
}

# ---------- the cluster ----------

resource "aws_eks_cluster" "this" {
  #checkov:skip=CKV_AWS_37:Control plane logs go to CloudWatch and cost per GB; turned on in the observability phase
  #checkov:skip=CKV_AWS_58:EKS already envelope-encrypts secrets with an AWS-owned key; a customer KMS key costs USD 1/month and adds nothing for dev
  #checkov:skip=CKV_AWS_39:Public endpoint is needed for kubectl from a laptop and from GitHub Actions (no VPN); every request still needs IAM auth; restrict with public_access_cidrs
  #checkov:skip=CKV_AWS_38:Same as CKV_AWS_39; the allowed CIDRs are a variable
  name     = var.cluster_name
  version  = var.kubernetes_version
  role_arn = aws_iam_role.cluster.arn

  # Who may use kubectl is managed with "access entries" (see access.tf), the
  # newer API-based method, instead of the old aws-auth ConfigMap.
  access_config {
    authentication_mode = "API"
    # Whoever creates the cluster becomes a cluster admin. That is the GitHub
    # Actions apply role, which will later install Argo CD and other add-ons.
    bootstrap_cluster_creator_admin_permissions = true
  }

  # Don't let EKS quietly install its own unmanaged copies of vpc-cni,
  # kube-proxy and CoreDNS. We install them as managed add-ons in addons.tf,
  # so their versions and settings live in this code.
  bootstrap_self_managed_addons = false

  # When this Kubernetes version leaves standard support, AWS upgrades the
  # cluster instead of moving it to "extended support", which costs six times
  # as much (USD 0.60 an hour).
  upgrade_policy {
    support_type = "STANDARD"
  }

  vpc_config {
    # EKS puts a few network interfaces for the control plane in these subnets.
    subnet_ids = var.control_plane_subnet_ids

    # The API server is reachable from the internet (so kubectl works from a
    # laptop and from GitHub Actions) and from inside the VPC (so nodes talk to
    # it without leaving the VPC). Every request still needs valid AWS IAM
    # credentials; this only controls who can reach the front door.
    endpoint_public_access  = true
    endpoint_private_access = true
    public_access_cidrs     = var.public_access_cidrs
  }

  tags = var.tags

  # The role's policy must exist before EKS tries to use it, and must still
  # exist while EKS deletes the cluster.
  depends_on = [aws_iam_role_policy_attachment.cluster]
}
