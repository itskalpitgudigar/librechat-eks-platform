variable "project" {
  description = "Short project name, used in resource names and tags."
  type        = string
  default     = "librechat-eks"
}

variable "environment" {
  description = "Environment name."
  type        = string
  default     = "dev"
}

variable "region" {
  description = "AWS region."
  type        = string
  default     = "ap-south-1"
}

variable "vpc_cidr" {
  description = "IP range of the dev VPC."
  type        = string
  default     = "10.20.0.0/16"
}

variable "az_count" {
  description = "Number of Availability Zones to use (EKS needs at least 2)."
  type        = number
  default     = 2
}

variable "interface_endpoints" {
  description = "Interface VPC endpoints to create (each ~USD 8/month per AZ). Empty = none."
  type        = list(string)
  default     = []
}

# ---------- EKS ----------

variable "cluster_enabled" {
  description = "The on/off switch. true = the EKS cluster and nodes exist (about USD 0.15/hour); false = deleted. Set from the DEV_CLUSTER_ENABLED GitHub variable, not in terraform.tfvars."
  type        = bool
  default     = false
}

variable "kubernetes_version" {
  description = "Kubernetes version of the cluster."
  type        = string
  default     = "1.36"
}

variable "public_access_cidrs" {
  description = "IP ranges allowed to reach the cluster API from the internet (IAM auth is still required)."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "node_count" {
  description = "Number of worker nodes."
  type        = number
  default     = 2
}

variable "node_capacity_type" {
  description = "SPOT or ON_DEMAND."
  type        = string
  default     = "SPOT"
}

variable "node_instance_types" {
  description = "EC2 instance types for the nodes."
  type        = list(string)
  default     = ["t3.medium", "t3a.medium"]
}

variable "sso_admin_permission_set" {
  description = "Name of the IAM Identity Center permission set whose role gets cluster-admin (the one behind the librechat-admin profile)."
  type        = string
  default     = "AdministratorAccess"
}

# ---------- Argo CD (phase 4) ----------

variable "argocd_chart_version" {
  description = "Version of the argo-cd Helm chart."
  type        = string
  default     = "10.20.0"
}

variable "gitops_repo_url" {
  description = "Git repository Argo CD deploys from."
  type        = string
  default     = "https://github.com/itskalpitgudigar/librechat-eks-platform.git"
}

variable "gitops_revision" {
  description = "Branch, tag or commit Argo CD deploys. main = whatever is merged."
  type        = string
  default     = "main"
}
