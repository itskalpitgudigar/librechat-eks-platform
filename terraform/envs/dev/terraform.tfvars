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
