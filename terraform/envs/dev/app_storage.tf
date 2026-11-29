# ---------- Data disks for MongoDB and Meilisearch (phase 5) ----------
#
# The cluster is deleted every time it is switched off. If Kubernetes created
# the databases' disks on demand (the usual "dynamic provisioning"), each
# switch-on would start with empty databases (no users, no chats), and each
# switch-off would leave the old disks behind in AWS, unattached but billed.
#
# So Terraform creates the two disks itself and keeps them (ALWAYS ON). Each
# new cluster is told their volume IDs (through the root Argo CD app, see
# main.tf) and mounts the same disks again: "static provisioning". Data
# survives switch-offs, and there is always exactly one disk per database.
#
# Cost: gp3 is about USD 0.0912 per GiB-month in Mumbai, so 4 + 2 GiB is
# about USD 0.55/month, whether the cluster is on or off.
#
# Catch: an EBS disk lives in ONE Availability Zone and can only attach to a
# server in that zone. Both disks are in the first AZ, so MongoDB and
# Meilisearch always run on the node there. The node group spreads its two
# nodes across both AZs, so there is normally one in each.

locals {
  data_volume_az = module.vpc.azs[0]

  data_volume_tags = {
    # The EBS CSI driver's AWS-managed policy only attaches volumes that carry
    # this tag (a guard against it touching unrelated disks).
    "ebs.csi.aws.com/cluster" = "true"
  }
}

resource "aws_ebs_volume" "mongodb" {
  #checkov:skip=CKV_AWS_189:Encrypted with the AWS-managed EBS key; a customer-managed KMS key costs USD 1/month
  availability_zone = local.data_volume_az
  size              = var.mongodb_volume_size_gib
  type              = "gp3" # 3000 IOPS baseline at any size, cheaper than gp2
  encrypted         = true

  tags = merge(local.data_volume_tags, {
    Name = "${local.name}-mongodb-data"
  })
}

resource "aws_ebs_volume" "meilisearch" {
  #checkov:skip=CKV_AWS_189:Encrypted with the AWS-managed EBS key; a customer-managed KMS key costs USD 1/month
  availability_zone = local.data_volume_az
  size              = var.meilisearch_volume_size_gib
  type              = "gp3"
  encrypted         = true

  tags = merge(local.data_volume_tags, {
    Name = "${local.name}-meilisearch-data"
  })
}
