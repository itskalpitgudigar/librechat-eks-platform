# EKS add-ons are the standard system software every cluster needs, installed
# and kept up to date by AWS. No addon_version is pinned, so each one gets the
# default version for our Kubernetes version.
#
# Order matters: the networking add-ons (vpc-cni, kube-proxy, pod identity
# agent) run on every node, so they go in before the nodes join. CoreDNS and
# the EBS CSI driver are normal pods, so they go in after there are nodes to
# run on (otherwise they wait, unhealthy, and Terraform times out).

# ---------- before the nodes ----------

# VPC CNI: gives every pod a real IP address from our VPC.
#
# Prefix delegation: by default each pod uses one IP slot on the node's network
# cards, and a t3.medium only has slots for 17 pods. With prefix delegation
# each slot holds a block of 16 addresses instead, so the limit is set by
# CPU/memory (EKS allows up to 110 pods on small instances) instead of IPs.
resource "aws_eks_addon" "vpc_cni" {
  cluster_name = aws_eks_cluster.this.name
  addon_name   = "vpc-cni"

  configuration_values = jsonencode({
    env = {
      ENABLE_PREFIX_DELEGATION = "true"
      WARM_PREFIX_TARGET       = "1" # keep one spare block of 16 ready per node
    }
  })

  # If someone changed the add-on by hand, Terraform's settings win.
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"

  tags = var.tags
}

# kube-proxy: routes traffic sent to a Kubernetes Service to one of its pods.
resource "aws_eks_addon" "kube_proxy" {
  cluster_name                = aws_eks_cluster.this.name
  addon_name                  = "kube-proxy"
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"
  tags                        = var.tags
}

# EKS Pod Identity agent: lets a pod get AWS permissions from an IAM role tied
# to its Kubernetes service account, so no AWS keys are ever stored in the
# cluster. The EBS CSI driver below uses it; later, External Secrets and the
# SRE agent will too.
resource "aws_eks_addon" "pod_identity_agent" {
  cluster_name                = aws_eks_cluster.this.name
  addon_name                  = "eks-pod-identity-agent"
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"
  tags                        = var.tags
}

# ---------- after the nodes ----------

# CoreDNS: the cluster's internal DNS, so a pod can reach "mongodb" by name.
resource "aws_eks_addon" "coredns" {
  cluster_name                = aws_eks_cluster.this.name
  addon_name                  = "coredns"
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"
  tags                        = var.tags

  depends_on = [aws_eks_node_group.default]
}

# EBS CSI driver: lets Kubernetes create, attach and delete EBS disks, so
# MongoDB and Meilisearch can keep their data when their pods restart or move.
#
# It needs AWS permissions to manage EBS volumes. It gets them through Pod
# Identity: the role below can only be assumed by the "ebs-csi-controller-sa"
# service account in kube-system, not by anything else on the node.
data "aws_iam_policy_document" "pod_identity_assume" {
  statement {
    actions = ["sts:AssumeRole", "sts:TagSession"]
    principals {
      type        = "Service"
      identifiers = ["pods.eks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "ebs_csi" {
  name               = "${var.cluster_name}-ebs-csi"
  description        = "Used by the EBS CSI driver in ${var.cluster_name} through EKS Pod Identity"
  assume_role_policy = data.aws_iam_policy_document.pod_identity_assume.json
  tags               = var.tags
}

resource "aws_iam_role_policy_attachment" "ebs_csi" {
  role       = aws_iam_role.ebs_csi.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AmazonEBSCSIDriverPolicy"
}

resource "aws_eks_addon" "ebs_csi" {
  cluster_name                = aws_eks_cluster.this.name
  addon_name                  = "aws-ebs-csi-driver"
  resolve_conflicts_on_create = "OVERWRITE"
  resolve_conflicts_on_update = "OVERWRITE"

  pod_identity_association {
    role_arn        = aws_iam_role.ebs_csi.arn
    service_account = "ebs-csi-controller-sa"
  }

  tags = var.tags

  depends_on = [
    aws_eks_node_group.default,
    aws_iam_role_policy_attachment.ebs_csi,
  ]
}
