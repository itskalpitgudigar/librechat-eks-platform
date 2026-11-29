variable "cluster_name" {
  description = "Name of the EKS cluster to install into."
  type        = string
}

variable "region" {
  description = "AWS region of the cluster."
  type        = string
}

variable "account_id" {
  description = "AWS account ID (used to scope IAM policies)."
  type        = string
}

variable "vpc_id" {
  description = "VPC of the cluster. Passed to the AWS Load Balancer Controller so it never has to look it up from the node's metadata."
  type        = string
}

variable "argocd_chart_version" {
  description = "Version of the argo-cd Helm chart (https://github.com/argoproj/argo-helm)."
  type        = string
  default     = "10.20.0"
}

variable "argocd_apps_chart_version" {
  description = "Version of the argocd-apps Helm chart, which creates the root Application."
  type        = string
  default     = "2.0.10"
}

variable "gitops_repo_url" {
  description = "Git repository Argo CD watches."
  type        = string
}

variable "gitops_revision" {
  description = "Branch, tag or commit of gitops_repo_url that Argo CD deploys."
  type        = string
  default     = "main"
}

variable "gitops_path" {
  description = "Folder in the repository that holds the root app-of-apps chart."
  type        = string
  default     = "gitops/root"
}

variable "secrets_prefix" {
  description = "Secrets Manager name prefix External Secrets may read, without a trailing slash, e.g. librechat-eks/dev. It can read <prefix>/* only."
  type        = string
}

variable "librechat_values" {
  description = "Values for the LibreChat app chart (gitops/apps/librechat), passed through the root Application: hostname, target group ARN, data volume IDs and so on. See terraform/envs/dev/main.tf."
  type        = any
  default     = {}
}

variable "tags" {
  description = "Extra tags for every AWS resource in this module."
  type        = map(string)
  default     = {}
}
