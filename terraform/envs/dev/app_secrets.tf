# ---------- App secrets (phase 5) ----------
#
# LibreChat, MongoDB and Meilisearch need passwords and encryption keys.
# Terraform generates them once and stores them in ONE AWS Secrets Manager
# secret, librechat-eks/dev/librechat (one secret costs USD 0.40/month; seven
# would cost seven times that). External Secrets in the cluster copies them
# into Kubernetes Secrets (gitops/apps/librechat/templates/external-secrets.yaml).
# Nothing secret is ever written to Git.
#
# ALWAYS ON, like the domain: the MongoDB data disk outlives the cluster, so
# its password must too, or MongoDB would refuse the next cluster's app.
#
# Two newer Terraform features keep the values out of the state file and out
# of plan output (which CI posts as a comment on public pull requests):
#
#   ephemeral "random_password"  a value that exists only while Terraform
#                                runs. It is never saved, and a new one is
#                                made on every run...
#   secret_string_wo             ...which is fine, because a "write-only"
#                                argument is sent to AWS only when
#                                secret_string_wo_version changes. Every other
#                                run ignores the fresh random values.
#
# So the secret is written once, on the first apply. To rotate everything,
# bump app_secrets_version, but read docs/runbooks/04-librechat.md first: the
# MongoDB users keep their old passwords inside the database.

ephemeral "random_password" "mongo_root" {
  length  = 32
  special = false # alphanumeric only, so it is safe inside a mongodb:// URL
}

ephemeral "random_password" "mongo_app" {
  length  = 32
  special = false
}

ephemeral "random_password" "meili_master_key" {
  length  = 32
  special = false
}

# LibreChat's encryption keys must be hex strings: CREDS_KEY 64 hex characters
# (32 bytes, AES-256), CREDS_IV 32 (16 bytes). The SHA-256 of a long random
# password is exactly 64 hex characters of randomness, so we use that.
ephemeral "random_password" "creds_key_seed" {
  length = 64
}

ephemeral "random_password" "creds_iv_seed" {
  length = 64
}

ephemeral "random_password" "jwt_secret_seed" {
  length = 64
}

ephemeral "random_password" "jwt_refresh_secret_seed" {
  length = 64
}

resource "aws_secretsmanager_secret" "librechat" {
  #checkov:skip=CKV_AWS_149:The AWS-managed key is enough for dev; a customer-managed KMS key costs USD 1/month
  #checkov:skip=CKV2_AWS_57:No automatic rotation; MongoDB users would need a rotation Lambda (see runbook 04)
  name        = "${var.project}/${var.environment}/librechat"
  description = "Generated passwords and keys for LibreChat, MongoDB and Meilisearch (read by External Secrets)"

  # Delete immediately instead of after the default 7-30 day waiting period, so
  # a destroy and re-create doesn't fail with "name already scheduled for
  # deletion". Fine for dev; use a waiting period in prod.
  recovery_window_in_days = 0
}

resource "aws_secretsmanager_secret_version" "librechat" {
  secret_id = aws_secretsmanager_secret.librechat.id

  # The JSON that External Secrets reads, one key per value. The key names are
  # used in gitops/apps/librechat/templates/external-secrets.yaml.
  secret_string_wo = jsonencode({
    "mongo-root-password" = ephemeral.random_password.mongo_root.result
    "mongo-app-password"  = ephemeral.random_password.mongo_app.result
    "meili-master-key"    = ephemeral.random_password.meili_master_key.result
    "creds-key"           = sha256(ephemeral.random_password.creds_key_seed.result)
    "creds-iv"            = substr(sha256(ephemeral.random_password.creds_iv_seed.result), 0, 32)
    "jwt-secret"          = sha256(ephemeral.random_password.jwt_secret_seed.result)
    "jwt-refresh-secret"  = sha256(ephemeral.random_password.jwt_refresh_secret_seed.result)
  })
  secret_string_wo_version = var.app_secrets_version
}

# Every "terraform plan" re-reads this secret (that's how Terraform checks a
# secret version still exists). The CI plan role is read-only through the
# AWS-managed ReadOnlyAccess policy, which on purpose does NOT include reading
# secret values. Rather than widen the plan role (that would mean re-applying
# the bootstrap stack by hand), this resource policy on the secret itself lets
# the plan role read just this one secret. Fork pull requests never get AWS
# credentials, so this doesn't open it to strangers.
data "aws_iam_policy_document" "librechat_secret" {
  statement {
    sid       = "TerraformPlanCanRefresh"
    actions   = ["secretsmanager:GetSecretValue", "secretsmanager:DescribeSecret"]
    resources = ["*"] # in a resource policy, "*" means "this secret"
    principals {
      type        = "AWS"
      identifiers = [data.aws_iam_role.github_plan.arn]
    }
  }
}

resource "aws_secretsmanager_secret_policy" "librechat" {
  secret_arn = aws_secretsmanager_secret.librechat.arn
  policy     = data.aws_iam_policy_document.librechat_secret.json
}
