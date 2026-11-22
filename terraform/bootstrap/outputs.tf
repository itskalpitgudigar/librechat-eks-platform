output "state_bucket" {
  description = "S3 bucket for Terraform remote state. Put this in every backend block."
  value       = aws_s3_bucket.state.bucket
}

output "github_plan_role_arn" {
  description = "Set as the GitHub repository variable AWS_PLAN_ROLE_ARN."
  value       = aws_iam_role.github_plan.arn
}

output "github_apply_role_arn" {
  description = "Set as the GitHub environment variable AWS_APPLY_ROLE_ARN (production environment)."
  value       = aws_iam_role.github_apply.arn
}

output "account_id" {
  value = local.account_id
}
