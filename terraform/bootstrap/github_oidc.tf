# GitHub Actions authenticates to AWS with short-lived OIDC tokens. No access
# keys are stored in GitHub.
#
#   plan role  : assumable from pull requests and from main. Read-only on the
#                account, read/write on the state bucket (for lock files).
#   apply role : assumable only from jobs in the protected GitHub environment
#                (default "production", which requires a reviewer to approve).

resource "aws_iam_openid_connect_provider" "github" {
  url            = "https://token.actions.githubusercontent.com"
  client_id_list = ["sts.amazonaws.com"]
}

locals {
  repo_full = "${var.github_owner}/${var.github_repo}"

  # GitHub sends the repository in the token's "sub" claim in one of two forms:
  #   classic:       repo:<owner>/<repo>:<context>
  #   immutable IDs: repo:<owner>@<owner_id>/<repo>@<repo_id>:<context>
  # Newer repositories get the second form. It pins the numeric IDs, so a repo
  # deleted and recreated under the same name cannot assume these roles. Both
  # forms are trusted here.
  repo_subjects = [
    "repo:${local.repo_full}",
    "repo:${var.github_owner}@${var.github_owner_id}/${var.github_repo}@${var.github_repo_id}",
  ]
}

# ---------- plan role ----------

data "aws_iam_policy_document" "plan_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringLike"
      variable = "token.actions.githubusercontent.com:sub"
      values = flatten([
        for r in local.repo_subjects : ["${r}:pull_request", "${r}:ref:refs/heads/main"]
      ])
    }
  }
}

resource "aws_iam_role" "github_plan" {
  name                 = "${var.project}-github-plan"
  description          = "terraform plan from GitHub Actions (read-only)"
  assume_role_policy   = data.aws_iam_policy_document.plan_trust.json
  max_session_duration = 3600
}

resource "aws_iam_role_policy_attachment" "plan_readonly" {
  role       = aws_iam_role.github_plan.name
  policy_arn = "arn:aws:iam::aws:policy/ReadOnlyAccess"
}

data "aws_iam_policy_document" "state_access" {
  statement {
    sid       = "ListStateBucket"
    actions   = ["s3:ListBucket"]
    resources = [aws_s3_bucket.state.arn]
  }
  statement {
    sid       = "ReadWriteStateAndLocks"
    actions   = ["s3:GetObject", "s3:PutObject", "s3:DeleteObject"]
    resources = ["${aws_s3_bucket.state.arn}/*"]
  }
}

resource "aws_iam_role_policy" "plan_state" {
  name   = "terraform-state"
  role   = aws_iam_role.github_plan.id
  policy = data.aws_iam_policy_document.state_access.json
}

# ---------- apply role ----------

data "aws_iam_policy_document" "apply_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.github.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values   = [for r in local.repo_subjects : "${r}:environment:${var.github_apply_environment}"]
    }
  }
}

resource "aws_iam_role" "github_apply" {
  name                 = "${var.project}-github-apply"
  description          = "terraform apply from the protected GitHub environment"
  assume_role_policy   = data.aws_iam_policy_document.apply_trust.json
  max_session_duration = 3600
}

# Building EKS needs broad rights (VPC, EC2, IAM roles, EKS, ELB...), so the
# apply role starts from AdministratorAccess and the guardrails below take the
# dangerous parts away. Tightening this to a custom policy is a later task.
resource "aws_iam_role_policy_attachment" "apply_admin" {
  #checkov:skip=CKV_AWS_274:Apply role needs broad rights to build EKS; limited by the guardrails policy and the protected environment
  role       = aws_iam_role.github_apply.name
  policy_arn = "arn:aws:iam::aws:policy/AdministratorAccess"
}

data "aws_iam_policy_document" "apply_guardrails" {
  statement {
    sid    = "NoHumanCredentials"
    effect = "Deny"
    actions = [
      "iam:CreateUser",
      "iam:CreateAccessKey",
      "iam:CreateLoginProfile",
      "iam:UpdateLoginProfile",
    ]
    resources = ["*"]
  }

  statement {
    sid       = "NoAccountOrOrgChanges"
    effect    = "Deny"
    actions   = ["organizations:*", "account:*", "billing:*", "aws-portal:Modify*"]
    resources = ["*"]
  }

  statement {
    sid    = "ProtectBootstrapRoles"
    effect = "Deny"
    actions = [
      "iam:UpdateAssumeRolePolicy",
      "iam:AttachRolePolicy",
      "iam:DetachRolePolicy",
      "iam:PutRolePolicy",
      "iam:DeleteRolePolicy",
      "iam:DeleteRole",
    ]
    resources = [
      aws_iam_role.github_plan.arn,
      "arn:aws:iam::${local.account_id}:role/${var.project}-github-apply",
    ]
  }

  statement {
    sid    = "ProtectStateBucket"
    effect = "Deny"
    actions = [
      "s3:DeleteBucket",
      "s3:PutBucketPolicy",
      "s3:DeleteBucketPolicy",
      "s3:PutBucketVersioning",
      "s3:PutLifecycleConfiguration",
    ]
    resources = [aws_s3_bucket.state.arn]
  }

  # Keep regional resources in the chosen region. Global services (IAM, STS,
  # CloudFront, Route 53, support, budgets, cost explorer) are exempt.
  statement {
    sid    = "StayInRegion"
    effect = "Deny"
    not_actions = [
      "iam:*", "sts:*", "cloudfront:*", "route53:*", "route53domains:*",
      "support:*", "budgets:*", "ce:*", "health:*", "trustedadvisor:*",
      "waf:*", "globalaccelerator:*", "s3:ListAllMyBuckets", "ecr-public:*",
    ]
    resources = ["*"]
    condition {
      test     = "StringNotEquals"
      variable = "aws:RequestedRegion"
      values   = [var.region, "us-east-1"]
    }
  }
}

resource "aws_iam_role_policy" "apply_guardrails" {
  name   = "guardrails"
  role   = aws_iam_role.github_apply.id
  policy = data.aws_iam_policy_document.apply_guardrails.json
}
