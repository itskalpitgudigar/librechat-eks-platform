locals {
  name         = "${var.project}-${var.environment}"
  cluster_name = local.name # the EKS cluster added in the next step uses this name
}

module "vpc" {
  source = "../../modules/vpc"

  name                = local.name
  cluster_name        = local.cluster_name
  cidr_block          = var.vpc_cidr
  az_count            = var.az_count
  interface_endpoints = var.interface_endpoints
}
