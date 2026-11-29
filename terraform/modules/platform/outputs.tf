output "argocd_namespace" {
  description = "Namespace Argo CD runs in."
  value       = helm_release.argocd.namespace
}

output "lb_controller_role_arn" {
  description = "IAM role used by the AWS Load Balancer Controller."
  value       = aws_iam_role.lb_controller.arn
}

output "external_secrets_role_arn" {
  description = "IAM role used by External Secrets Operator."
  value       = aws_iam_role.external_secrets.arn
}
