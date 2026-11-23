variable "name" {
  description = "Name prefix for every resource, for example \"librechat-eks-dev\"."
  type        = string
}

variable "cluster_name" {
  description = "Name of the EKS cluster that will use this VPC. Used in the kubernetes.io/cluster/<name> subnet tag."
  type        = string
}

variable "cidr_block" {
  description = "IP range of the whole VPC. A /16 gives 65,536 addresses."
  type        = string
  default     = "10.20.0.0/16"

  validation {
    condition     = can(cidrhost(var.cidr_block, 0)) && tonumber(split("/", var.cidr_block)[1]) <= 16
    error_message = "cidr_block must be a valid IPv4 CIDR of size /16 or larger."
  }
}

variable "az_count" {
  description = "How many Availability Zones (separate data centres) to spread the subnets over. EKS needs at least 2."
  type        = number
  default     = 2

  validation {
    condition     = var.az_count >= 2 && var.az_count <= 3
    error_message = "az_count must be 2 or 3."
  }
}

variable "interface_endpoints" {
  description = <<-EOT
    AWS services to reach privately through interface VPC endpoints, by short
    name (for example ["ecr.api", "ecr.dkr", "sts", "ec2", "eks-auth", "logs"]).
    Each one costs about USD 0.011 an hour per AZ it sits in (~USD 8/month in
    ap-south-1), so the default is none. They are only needed when nodes run in
    the private subnets without a NAT. See docs/runbooks/01-network.md.
  EOT
  type        = list(string)
  default     = []
}

variable "interface_endpoints_single_az" {
  description = "Put interface endpoints in one AZ only, which halves their cost. Traffic from the other AZ still works, it just crosses AZs."
  type        = bool
  default     = true
}

variable "tags" {
  description = "Extra tags for every resource in this module."
  type        = map(string)
  default     = {}
}
