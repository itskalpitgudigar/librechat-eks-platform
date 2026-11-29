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

locals {
  # Access entries need the role's full ARN, including its path:
  #   arn:aws:iam::<account>:role/aws-reserved/sso.amazonaws.com/<region>/AWSReservedSSO_...
  # EKS rejects the short form without the path as "invalid principal". (The
  # short form is only for the old aws-auth ConfigMap.) EKS still matches your
  # kubectl requests to this entry, because it resolves the role you log in as
  # to its full ARN.
  sso_admin_role_arns = sort(tolist(data.aws_iam_roles.sso_admin.arns))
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

  # Lets the read-only CI plan job see what Helm has installed (see access.tf).
  plan_role_arn = data.aws_iam_role.github_plan.arn
}

# The read-only role that runs "terraform plan" in GitHub Actions (created by
# the bootstrap stack).
data "aws_iam_role" "github_plan" {
  name = "${var.project}-github-plan"
}

data "aws_caller_identity" "current" {}

# ---------- Argo CD and the add-ons' IAM (phase 4), app settings (phase 5) ----------
#
# Same on/off switch as the cluster. On: Terraform installs Argo CD, and Argo
# CD installs the rest from gitops/. Off: removed together with the cluster.
#
# depends_on waits for the WHOLE eks module (nodes, CoreDNS...), not just the
# control plane, so Argo CD's pods have somewhere to run.

module "platform" {
  source = "../../modules/platform"
  count  = var.cluster_enabled ? 1 : 0

  cluster_name = local.cluster_name
  region       = var.region
  account_id   = data.aws_caller_identity.current.account_id
  vpc_id       = module.vpc.vpc_id

  argocd_chart_version = var.argocd_chart_version
  gitops_repo_url      = var.gitops_repo_url
  gitops_revision      = var.gitops_revision

  secrets_prefix = "${var.project}/${var.environment}"

  # Facts the LibreChat chart (gitops/apps/librechat) needs that only
  # Terraform knows. They reach it through the root Argo CD Application.
  librechat_values = {
    hostname         = var.app_hostname
    secretsManagerId = aws_secretsmanager_secret.librechat.name
    targetGroupArn   = module.alb[0].target_group_arn
    dataVolumes = {
      zone = local.data_volume_az
      mongodb = {
        volumeId = aws_ebs_volume.mongodb.id
        size     = "${aws_ebs_volume.mongodb.size}Gi"
      }
      meilisearch = {
        volumeId = aws_ebs_volume.meilisearch.id
        size     = "${aws_ebs_volume.meilisearch.size}Gi"
      }
    }
  }

  # The secret must hold a value before External Secrets tries to read it.
  depends_on = [module.eks, aws_secretsmanager_secret_version.librechat]
}

# ---------- Load balancer and DNS record for LibreChat (phase 5) ----------
#
# Same on/off switch as the cluster: the ALB costs about USD 0.024/hour, so it
# only exists while the cluster does. Terraform owns it (not the cluster), so
# switching off deletes it cleanly; nothing is orphaned. Why this instead of a
# Kubernetes Ingress + ExternalDNS: see terraform/modules/alb/main.tf.
#
# On switch-off Terraform deletes this before the cluster (it depends on the
# cluster's security group), and llm.infrahive.in stops resolving.

module "alb" {
  source = "../../modules/alb"
  count  = var.cluster_enabled ? 1 : 0

  name              = local.name
  vpc_id            = module.vpc.vpc_id
  vpc_cidr          = var.vpc_cidr
  public_subnet_ids = module.vpc.public_subnet_ids

  # The validation resource's ARN (not the certificate's), so the HTTPS
  # listener waits until the certificate is actually issued.
  certificate_arn = aws_acm_certificate_validation.app.certificate_arn

  cluster_security_group_id = module.eks[0].cluster_security_group_id

  hostname = var.app_hostname
  zone_id  = data.aws_route53_zone.main.zone_id
}
