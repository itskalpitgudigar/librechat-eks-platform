output "vpc_id" {
  description = "ID of the dev VPC."
  value       = module.vpc.vpc_id
}

output "azs" {
  description = "Availability Zones in use."
  value       = module.vpc.azs
}

output "public_subnet_ids" {
  description = "Public subnet IDs."
  value       = module.vpc.public_subnet_ids
}

output "private_subnet_ids" {
  description = "Private subnet IDs."
  value       = module.vpc.private_subnet_ids
}

output "cluster_name" {
  description = "EKS cluster name (null while the cluster is switched off)."
  value       = one(module.eks[*].cluster_name)
}

output "cluster_endpoint" {
  description = "Kubernetes API URL (null while the cluster is switched off)."
  value       = one(module.eks[*].cluster_endpoint)
}

output "cluster_admin_role_arns" {
  description = "IAM roles given cluster-admin through access entries."
  value       = local.sso_admin_role_arns
}

output "kubeconfig_command" {
  description = "Run this on your laptop to point kubectl at the cluster."
  value       = var.cluster_enabled ? "aws eks update-kubeconfig --region ${var.region} --name ${local.cluster_name} --profile librechat-admin" : "cluster is switched off"
}

output "argocd_ui_commands" {
  description = "How to open the Argo CD web UI from your laptop (PowerShell)."
  value = var.cluster_enabled ? join("\n", [
    "kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath=\"{.data.password}\"  # base64; decode it, see docs/runbooks/03-argocd.md",
    "kubectl -n argocd port-forward svc/argocd-server 8080:80",
    "then open http://localhost:8080 and log in as admin",
  ]) : "cluster is switched off"
}
