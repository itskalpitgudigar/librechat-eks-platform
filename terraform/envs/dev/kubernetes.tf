# How Terraform's Helm provider reaches the cluster's Kubernetes API.
#
# The tricky part is the on/off switch. Helm needs the cluster's address in
# three situations:
#
#   switching ON   the cluster doesn't exist yet. Its address comes from the
#                  eks module and is only known mid-apply, which Terraform
#                  handles: Helm connects after the cluster is built.
#   staying ON     the eks module knows the address.
#   switching OFF  the eks module is being removed (count = 0), so it no
#                  longer provides an address, but Helm must still connect to
#                  uninstall Argo CD before the cluster is deleted. So we also
#                  look the cluster up directly in AWS, if it exists.
#
# try() takes the first of these that works.

data "aws_eks_clusters" "all" {}

data "aws_eks_cluster" "existing" {
  count = contains(data.aws_eks_clusters.all.names, local.cluster_name) ? 1 : 0
  name  = local.cluster_name
}

locals {
  kubernetes_host = try(
    module.eks[0].cluster_endpoint,
    data.aws_eks_cluster.existing[0].endpoint,
    null,
  )
  kubernetes_ca = try(
    base64decode(module.eks[0].cluster_certificate_authority_data),
    base64decode(data.aws_eks_cluster.existing[0].certificate_authority[0].data),
    null,
  )
}

provider "helm" {
  kubernetes = {
    host                   = local.kubernetes_host
    cluster_ca_certificate = local.kubernetes_ca

    # Log in the same way kubectl does: ask AWS for a short-lived token for
    # whichever IAM role is running Terraform (the plan or apply role in CI).
    exec = {
      api_version = "client.authentication.k8s.io/v1beta1"
      command     = "aws"
      args        = ["eks", "get-token", "--cluster-name", local.cluster_name, "--region", var.region]
    }
  }
}
