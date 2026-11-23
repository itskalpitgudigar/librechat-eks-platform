variable "project" {
  description = "Short project name, used in resource names and tags."
  type        = string
  default     = "librechat-eks"
}

variable "region" {
  description = "Primary AWS region."
  type        = string
  default     = "ap-south-1"
}

variable "alert_email" {
  description = "Email address that receives budget and cost anomaly alerts."
  type        = string
}

variable "monthly_budget_usd" {
  description = "Monthly AWS cost budget in USD. Alerts fire at 50%, 80% and 100% actual, and 100% forecast."
  type        = number
  default     = 40
}

variable "anomaly_threshold_usd" {
  description = "Cost anomaly alert fires when an anomaly's total impact exceeds this many USD."
  type        = number
  default     = 5
}

variable "existing_anomaly_monitor_arn" {
  description = "ARN of an existing per-service Cost Anomaly monitor to reuse (AWS allows one per account). Leave empty to create one."
  type        = string
  default     = ""
}

variable "github_owner" {
  description = "GitHub user or organization that owns the repository."
  type        = string
}

variable "github_repo" {
  description = "Repository name (without the owner)."
  type        = string
  default     = "librechat-eks-platform"
}

variable "github_owner_id" {
  description = "Numeric ID of the GitHub owner (https://api.github.com/users/<owner>, field \"id\"). Used in the immutable-ID form of the OIDC subject."
  type        = string
  default     = "359935187"
}

variable "github_repo_id" {
  description = "Numeric ID of the repository (https://api.github.com/repos/<owner>/<repo>, field \"id\"). Used in the immutable-ID form of the OIDC subject."
  type        = string
  default     = "1467812801"
}

variable "github_apply_environment" {
  description = "GitHub environment whose jobs may assume the apply role. Protect it with a required reviewer."
  type        = string
  default     = "production"
}
