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

# ---------- LibreChat (phase 5) ----------

variable "hosted_zone_id" {
  description = "Route 53 public hosted zone the app's records go in (infrahive.in). Shared with another project: this stack only writes records under app_hostname."
  type        = string
  default     = "Z0388855P26A1XUB1FDA"
}

variable "app_hostname" {
  description = "Public hostname of LibreChat. Must be inside the hosted zone."
  type        = string
  default     = "llm.infrahive.in"
}

variable "app_secrets_version" {
  description = "Bump (1 -> 2) to generate and store new app passwords and keys. Read docs/runbooks/04-librechat.md first: MongoDB keeps the old passwords."
  type        = number
  default     = 1
}

variable "mongodb_volume_size_gib" {
  description = "Size of MongoDB's data disk in GiB. Can be increased later (never decreased)."
  type        = number
  default     = 4
}

variable "meilisearch_volume_size_gib" {
  description = "Size of Meilisearch's data disk in GiB. Can be increased later (never decreased)."
  type        = number
  default     = 2
}

# ---------- InfraHive image (phase 6) ----------

variable "image_repository_name" {
  description = "Name of the ECR repository for the InfraHive (branded LibreChat) image."
  type        = string
  default     = "infrahive/librechat"
}

variable "image_keep_count" {
  description = "How many images the ECR lifecycle policy keeps (older ones are deleted). Each is a possible rollback target."
  type        = number
  default     = 5
}

variable "github_owner" {
  description = "GitHub user that owns this repository (for the image push role's trust policy)."
  type        = string
  default     = "itskalpitgudigar"
}

variable "github_repo" {
  description = "This repository's name, without the owner."
  type        = string
  default     = "librechat-eks-platform"
}

variable "github_owner_id" {
  description = "Numeric GitHub ID of the owner (GitHub's immutable-ID OIDC subject form; same value as in terraform/bootstrap)."
  type        = string
  default     = "359935187"
}

variable "github_repo_id" {
  description = "Numeric GitHub ID of this repository (same value as in terraform/bootstrap)."
  type        = string
  default     = "1467812801"
}
