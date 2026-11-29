variable "name" {
  description = "Name prefix for the load balancer, target group and security group, e.g. librechat-eks-dev."
  type        = string
}

variable "vpc_id" {
  description = "VPC the load balancer and the pods are in."
  type        = string
}

variable "vpc_cidr" {
  description = "IP range of the VPC (the load balancer may only send traffic inside it)."
  type        = string
}

variable "public_subnet_ids" {
  description = "Public subnets for the load balancer (at least two AZs)."
  type        = list(string)
}

variable "certificate_arn" {
  description = "ARN of an ISSUED ACM certificate for the hostname, in the same region."
  type        = string
}

variable "cluster_security_group_id" {
  description = "Security group of the EKS nodes (and so of the pods). The load balancer gets permission to reach app_port in it."
  type        = string
}

variable "app_port" {
  description = "Port the app listens on inside its pods."
  type        = number
  default     = 3080
}

variable "health_check_path" {
  description = "HTTP path that answers 200 when a pod is healthy."
  type        = string
  default     = "/health"
}

variable "hostname" {
  description = "Public name pointed at the load balancer, e.g. llm.infrahive.in."
  type        = string
}

variable "zone_id" {
  description = "Route 53 hosted zone the hostname record goes in."
  type        = string
}

variable "idle_timeout" {
  description = "Seconds a connection may sit with no data before the load balancer closes it. Raised from 60 so slow LLM answers aren't cut off."
  type        = number
  default     = 300
}

variable "tags" {
  description = "Extra tags for every AWS resource in this module."
  type        = map(string)
  default     = {}
}
