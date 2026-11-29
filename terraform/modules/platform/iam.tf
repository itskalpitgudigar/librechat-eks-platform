# AWS permissions for the add-ons that Argo CD installs.
#
# Argo CD installs the software (from gitops/ in this repo), but the AWS side
# of it, "which IAM role may this pod use?", has to exist in AWS, so Terraform
# creates it here. Each add-on gets its own role through EKS Pod Identity:
#
#   pod runs as service account X in namespace Y
#     -> the Pod Identity agent on the node sees the association below
#     -> hands the pod short-lived credentials for role Z
#
# No AWS keys are stored anywhere, and only that one service account can use
# the role. The association can be created before the add-on is installed;
# the pod picks it up when it starts.

# Trust policy shared by both roles: only the EKS Pod Identity service may
# assume them (it then gives the credentials to the matching pod).
locals {
  pod_identity_trust = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "pods.eks.amazonaws.com" }
      Action    = ["sts:AssumeRole", "sts:TagSession"]
    }]
  })
}

# ---------- AWS Load Balancer Controller ----------
#
# Watches Kubernetes Ingress objects and creates AWS Application Load
# Balancers (ALBs) for them. That needs broad EC2 and ELB permissions, so we
# use the official policy published with the controller (copied into
# policies/ from the v3.7.0 release; update it when upgrading the controller).

resource "aws_iam_role" "lb_controller" {
  name               = "${var.cluster_name}-aws-lb-controller"
  description        = "AWS Load Balancer Controller in ${var.cluster_name}, through EKS Pod Identity"
  assume_role_policy = local.pod_identity_trust
  tags               = var.tags
}

resource "aws_iam_role_policy" "lb_controller" {
  #checkov:skip=CKV_AWS_355:Official upstream policy; the controller must describe/create load balancers and security groups it doesn't know in advance
  #checkov:skip=CKV_AWS_290:Same as CKV_AWS_355; writes are limited by the elbv2.k8s.aws/cluster tag conditions in the policy
  name = "aws-load-balancer-controller"
  role = aws_iam_role.lb_controller.id
  # jsondecode + jsonencode just strips the whitespace, to stay well under
  # IAM's size limit for inline policies.
  policy = jsonencode(jsondecode(file("${path.module}/policies/aws-load-balancer-controller.json")))
}

resource "aws_eks_pod_identity_association" "lb_controller" {
  cluster_name    = var.cluster_name
  namespace       = "kube-system"
  service_account = "aws-load-balancer-controller" # must match gitops/root/templates/aws-load-balancer-controller.yaml
  role_arn        = aws_iam_role.lb_controller.arn
  tags            = var.tags
}

# ---------- External Secrets Operator ----------
#
# Copies secrets from AWS Secrets Manager into Kubernetes Secrets, so real
# passwords and API keys never go in Git. It may only READ, and only secrets
# whose names start with "<secrets_prefix>/" (e.g. librechat-eks/dev/...).

resource "aws_iam_role" "external_secrets" {
  name               = "${var.cluster_name}-external-secrets"
  description        = "External Secrets Operator in ${var.cluster_name}, through EKS Pod Identity"
  assume_role_policy = local.pod_identity_trust
  tags               = var.tags
}

resource "aws_iam_role_policy" "external_secrets" {
  name = "read-project-secrets"
  role = aws_iam_role.external_secrets.id
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid    = "ReadProjectSecrets"
      Effect = "Allow"
      Action = [
        "secretsmanager:GetSecretValue",
        "secretsmanager:DescribeSecret",
        "secretsmanager:ListSecretVersionIds",
        "secretsmanager:GetResourcePolicy",
      ]
      # Secrets Manager adds a random 6-character suffix to every secret ARN,
      # hence the trailing *.
      Resource = "arn:aws:secretsmanager:${var.region}:${var.account_id}:secret:${var.secrets_prefix}/*"
    }]
  })
}

resource "aws_eks_pod_identity_association" "external_secrets" {
  cluster_name    = var.cluster_name
  namespace       = "external-secrets"
  service_account = "external-secrets" # must match gitops/root/templates/external-secrets.yaml
  role_arn        = aws_iam_role.external_secrets.arn
  tags            = var.tags
}
