# ---------- Container registry for the InfraHive image (phase 6) ----------
#
# ALWAYS ON, outside the cluster on/off switch: an ECR repository costs
# nothing by itself, and images must survive switch-offs so a fresh cluster
# can pull them straight away.
#
# What it costs: storage only, USD 0.10 per GB-month. Images that share layers
# (every InfraHive image shares the ~1 GB LibreChat base) store those layers
# once, and the lifecycle policy below deletes old images, so expect about
# USD 0.10-0.30 a month. Pulls from EKS in the same region are free.
#
# Who can do what:
#   GitHub Actions (main branch only)  push, through the role below (OIDC)
#   the EKS nodes                      pull, through the AWS-managed
#                                      AmazonEC2ContainerRegistryPullOnly
#                                      policy on the node role (modules/eks)

resource "aws_ecr_repository" "infrahive" {
  #checkov:skip=CKV_AWS_136:Encrypted with AES-256 (AWS-managed key); a customer-managed KMS key costs USD 1/month
  name = var.image_repository_name

  # A tag, once pushed, can never point at a different image. "v0.8.9-a1b2c3d"
  # always means exactly one image, so a rollback really goes back.
  image_tag_mutability = "IMMUTABLE"

  # Free "basic" scan for known vulnerabilities (CVEs) on every push. Results
  # show in the ECR console under the image.
  image_scanning_configuration {
    scan_on_push = true
  }

  encryption_configuration {
    encryption_type = "AES256"
  }
}

resource "aws_ecr_lifecycle_policy" "infrahive" {
  repository = aws_ecr_repository.infrahive.name

  # ECR applies these rules by itself, about once a day.
  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Delete untagged images (left behind by failed pushes) after 1 day"
        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = 1
        }
        action = { type = "expire" }
      },
      {
        rulePriority = 2
        description  = "Keep only the newest ${var.image_keep_count} images"
        selection = {
          tagStatus   = "any"
          countType   = "imageCountMoreThan"
          countNumber = var.image_keep_count
        }
        action = { type = "expire" }
      },
    ]
  })
}

# ---------- Role GitHub Actions uses to push images ----------
#
# Same idea as the plan/apply roles from the bootstrap stack: GitHub hands the
# workflow a short-lived OIDC token, AWS checks who it is from, and lends the
# workflow this role for up to an hour. No AWS keys are stored in GitHub.
#
# Only workflow runs on the main branch can assume it, so a pull request (even
# one from a stranger, the repo is public) can build the image but not push it.

# The GitHub OIDC provider the bootstrap stack created (one per account).
data "aws_iam_openid_connect_provider" "github" {
  url = "https://token.actions.githubusercontent.com"
}

data "aws_iam_policy_document" "image_push_trust" {
  statement {
    actions = ["sts:AssumeRoleWithWebIdentity"]
    principals {
      type        = "Federated"
      identifiers = [data.aws_iam_openid_connect_provider.github.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:aud"
      values   = ["sts.amazonaws.com"]
    }
    # The repository and branch, in both forms GitHub may send (see
    # terraform/bootstrap/github_oidc.tf for why there are two).
    condition {
      test     = "StringEquals"
      variable = "token.actions.githubusercontent.com:sub"
      values = [
        "repo:${var.github_owner}/${var.github_repo}:ref:refs/heads/main",
        "repo:${var.github_owner}@${var.github_owner_id}/${var.github_repo}@${var.github_repo_id}:ref:refs/heads/main",
      ]
    }
  }
}

resource "aws_iam_role" "image_push" {
  name                 = "${var.project}-github-image-push"
  description          = "Push the InfraHive image to ECR from GitHub Actions (main branch)"
  assume_role_policy   = data.aws_iam_policy_document.image_push_trust.json
  max_session_duration = 3600
}

data "aws_iam_policy_document" "image_push" {
  # Logging in to ECR ("docker login") is account-wide; AWS has no way to
  # scope this one action to a repository. It grants nothing by itself.
  statement {
    sid       = "EcrLogin"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }

  # Push (and read back) images in this one repository only.
  statement {
    sid = "PushToInfraHiveRepo"
    actions = [
      "ecr:BatchCheckLayerAvailability",
      "ecr:InitiateLayerUpload",
      "ecr:UploadLayerPart",
      "ecr:CompleteLayerUpload",
      "ecr:PutImage",
      "ecr:BatchGetImage",
      "ecr:GetDownloadUrlForLayer",
      "ecr:DescribeImages",
    ]
    resources = [aws_ecr_repository.infrahive.arn]
  }
}

resource "aws_iam_role_policy" "image_push" {
  name   = "ecr-push-infrahive"
  role   = aws_iam_role.image_push.id
  policy = data.aws_iam_policy_document.image_push.json
}
