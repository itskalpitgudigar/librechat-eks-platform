# Worker nodes: the EC2 servers our pods actually run on. A "managed node
# group" means AWS launches them, joins them to the cluster, replaces broken
# ones and drains them gracefully when they are replaced or upgraded.

# ---------- IAM role the nodes use ----------

data "aws_iam_policy_document" "node_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "node" {
  name               = "${var.cluster_name}-node"
  description        = "Assumed by the worker nodes of ${var.cluster_name}"
  assume_role_policy = data.aws_iam_policy_document.node_assume.json
  tags               = var.tags
}

# Three AWS-managed policies every EKS node needs:
#   - WorkerNodePolicy: join the cluster and describe itself.
#   - CNI_Policy: lets the VPC CNI (the pod networking add-on, which runs on
#     every node) hand out VPC IP addresses to pods. Giving it to the node role
#     is the simple, reliable option; moving it to its own pod-identity role is
#     a later hardening step.
#   - ContainerRegistryPullOnly: pull container images from ECR.
resource "aws_iam_role_policy_attachment" "node" {
  for_each = toset([
    "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy",
    "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy",
    "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryPullOnly",
  ])

  role       = aws_iam_role.node.name
  policy_arn = each.value
}

# ---------- the node group ----------

resource "aws_eks_node_group" "default" {
  cluster_name    = aws_eks_cluster.this.name
  node_group_name = "default"
  node_role_arn   = aws_iam_role.node.arn
  subnet_ids      = var.node_subnet_ids

  # Spot = spare EC2 capacity at roughly a third of the normal price. AWS can
  # take a Spot server back with two minutes' notice; the node group then
  # drains it and launches a replacement. Listing more than one instance type
  # gives AWS more spare pools to pick from, so we are less likely to get none.
  capacity_type  = var.node_capacity_type
  instance_types = var.node_instance_types

  # Amazon Linux 2023, the current EKS-optimised OS image for x86 servers.
  ami_type  = "AL2023_x86_64_STANDARD"
  disk_size = var.node_disk_size

  # A fixed number of nodes for now (no autoscaler yet).
  scaling_config {
    desired_size = var.node_count
    min_size     = var.node_count
    max_size     = var.node_count + 1 # room for one extra node during an update
  }

  # During an upgrade, replace one node at a time.
  update_config {
    max_unavailable = 1
  }

  labels = {
    "role" = "general"
  }

  tags = var.tags

  depends_on = [
    # Nodes need their IAM permissions before they boot...
    aws_iam_role_policy_attachment.node,
    # ...and pod networking must already be configured (with prefix delegation
    # on) when they join, so EKS sets each node's pod limit correctly.
    aws_eks_addon.vpc_cni,
    aws_eks_addon.kube_proxy,
    aws_eks_addon.pod_identity_agent,
  ]
}
