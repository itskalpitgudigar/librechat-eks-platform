locals {
  name         = "${var.project}-${var.environment}"
  cluster_name = local.name
}

module "vpc" {
  source = "../../modules/vpc"

  name                = local.name
  cluster_name        = local.cluster_name
  cidr_block          = var.vpc_cidr
  az_count            = var.az_count
  interface_endpoints = var.interface_endpoints
}

# ---------- EKS cluster (the on/off switch) ----------
#
# The control plane costs USD 0.10 an hour just for existing, so "off" means
# the cluster and its nodes are deleted, not paused. The VPC above stays (it is
# free), so switching back on takes about 15 minutes.
#
# count = 1 builds the cluster, count = 0 deletes it. cluster_enabled is set
# by the DEV_CLUSTER_ENABLED GitHub variable, see docs/runbooks/02-eks-cluster.md.

# Your IAM Identity Center (SSO) login shows up in IAM as a role named
# AWSReservedSSO_<permission set>_<random>. Look it up so we don't hard-code
# the random part.
data "aws_iam_roles" "sso_admin" {
  name_regex  = "^AWSReservedSSO_${var.sso_admin_permission_set}_.*"
  path_prefix = "/aws-reserved/sso.amazonaws.com/"
}

data "aws_caller_identity" "current" {}

locals {
  # EKS access entries want the role ARN without the /aws-reserved/... path.
  sso_admin_role_arns = [
    for n in data.aws_iam_roles.sso_admin.names :
    "arn:aws:iam::${data.aws_caller_identity.current.account_id}:role/${n}"
  ]
}

module "eks" {
  source = "../../modules/eks"
  count  = var.cluster_enabled ? 1 : 0

  cluster_name       = local.cluster_name
  kubernetes_version = var.kubernetes_version

  # Control plane interfaces in the private subnets (they never need the
  # internet); nodes in the public subnets, because there is no NAT gateway.
  control_plane_subnet_ids = module.vpc.private_subnet_ids
  node_subnet_ids          = module.vpc.public_subnet_ids
  public_access_cidrs      = var.public_access_cidrs

  node_count          = var.node_count
  node_capacity_type  = var.node_capacity_type
  node_instance_types = var.node_instance_types

  admin_role_arns = local.sso_admin_role_arns
}
