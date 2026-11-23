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
