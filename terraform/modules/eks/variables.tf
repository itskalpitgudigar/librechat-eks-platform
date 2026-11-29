variable "cluster_name" {
  description = "Name of the EKS cluster. Must match the kubernetes.io/cluster/<name> tag on the VPC subnets."
  type        = string
}

variable "kubernetes_version" {
  description = "Kubernetes version of the control plane (and, by default, of the nodes)."
  type        = string
  default     = "1.36"
}

variable "control_plane_subnet_ids" {
  description = "Subnets (in at least 2 AZs) where EKS places the control plane's network interfaces."
  type        = list(string)
}

variable "node_subnet_ids" {
  description = "Subnets the worker nodes are launched in."
  type        = list(string)
}

variable "public_access_cidrs" {
  description = "IP ranges allowed to reach the cluster's public API endpoint. Requests still need IAM credentials."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "node_count" {
  description = "Number of worker nodes."
  type        = number
  default     = 2

  validation {
    condition     = var.node_count >= 1 && var.node_count <= 5
    error_message = "node_count must be between 1 and 5."
  }
}

variable "node_capacity_type" {
  description = "SPOT (cheap, can be reclaimed by AWS) or ON_DEMAND."
  type        = string
  default     = "SPOT"

  validation {
    condition     = contains(["SPOT", "ON_DEMAND"], var.node_capacity_type)
    error_message = "node_capacity_type must be SPOT or ON_DEMAND."
  }
}

variable "node_instance_types" {
  description = "EC2 instance types the node group may use. Several similar types make Spot capacity easier to get."
  type        = list(string)
  default     = ["t3.medium", "t3a.medium"]
}

variable "node_disk_size" {
  description = "Root disk size of each node, in GiB (holds the OS and container images)."
  type        = number
  default     = 20
}

variable "admin_role_arns" {
  description = "IAM role ARNs to give cluster-admin access. Use the full ARN, including any path (SSO roles live under aws-reserved/sso.amazonaws.com/<region>/)."
  type        = list(string)
  default     = []
}

variable "tags" {
  description = "Extra tags for every resource in this module."
  type        = map(string)
  default     = {}
}

variable "plan_role_arn" {
  description = "IAM role of the read-only 'terraform plan' CI job. Gets read-only Kubernetes access in plan_role_namespaces so plans can see Helm releases. null = none."
  type        = string
  default     = null
}

variable "plan_role_namespaces" {
  description = "Namespaces the plan role may read (Helm stores its release records as Secrets there)."
  type        = list(string)
  default     = ["argocd"]
}
