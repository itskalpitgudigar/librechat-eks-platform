# Settings for the dev environment. Committed on purpose: nothing here is
# secret. Never put passwords or keys in this file.

vpc_cidr = "10.20.0.0/16"
az_count = 2

# No interface endpoints: nodes go in the public subnets, which is the cheapest
# setup. To run nodes in the private subnets instead, list the endpoints here,
# for example:
#   interface_endpoints = ["ecr.api", "ecr.dkr", "sts", "ec2", "eks-auth", "logs"]
# That costs about USD 8/month each (single AZ). See docs/runbooks/01-network.md.
interface_endpoints = []

# ---------- EKS ----------
# The on/off switch (cluster_enabled) is NOT set here: it comes from the
# DEV_CLUSTER_ENABLED GitHub variable, so flipping it needs no pull request.
kubernetes_version  = "1.36"
node_count          = 2
node_capacity_type  = "SPOT"
node_instance_types = ["t3.medium", "t3a.medium"]

# Anyone can reach the API URL, but every request needs your AWS login. To lock
# it to your home IP, put it here, e.g. ["203.0.113.7/32"] (GitHub Actions
# would then also need its IP ranges, so leave it open for now).
public_access_cidrs = ["0.0.0.0/0"]
