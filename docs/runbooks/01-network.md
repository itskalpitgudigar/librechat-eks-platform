# Runbook 01: The dev network (VPC)

This is step 1 of building the EKS environment: the **network** only. No
Kubernetes cluster yet. The network on its own costs **USD 0 a month**.

Code: [`terraform/modules/vpc/`](../../terraform/modules/vpc/) (the reusable
recipe) and [`terraform/envs/dev/`](../../terraform/envs/dev/) (the dev copy of
it, with dev settings).

---

## 1. What we are building, in plain words

Think of AWS as a huge office building. A **VPC** (Virtual Private Cloud) is
your own private floor in it: nobody else's computers are on it, and you decide
where the doors are.

| Piece | Office analogy | What it does here |
|---|---|---|
| **VPC** `10.20.0.0/16` | your floor | A private network with 65,536 IP addresses for our servers. |
| **Availability Zone (AZ)** | two separate buildings | `ap-south-1a` and `ap-south-1b`: separate data centres in Mumbai. If one has a problem, the other keeps running. EKS insists on at least two. |
| **Public subnet** (one per AZ) | rooms with a street door | Things here can talk to the internet, and get a public IP address. |
| **Private subnet** (one per AZ) | rooms with no outside door | Things here can only talk to things inside the VPC (and to S3, see below). |
| **Internet gateway** | the street door | The single connection between the VPC and the internet. |
| **Route table** | the signs in the corridor | Rules saying where traffic goes. The public one says "internet traffic goes to the internet gateway". The private one has no such rule. |
| **S3 gateway endpoint** | a private lift to the storage room | Lets servers reach Amazon S3 without going through the internet. Free. Container images from ECR are stored in S3, so this helps image downloads too. |
| **Default security group** | | AWS makes one with every VPC. We strip its rules so nothing uses it by accident. |

```
                         internet
                            |
                    [internet gateway]
                            |
   +------------------- VPC 10.20.0.0/16 -------------------+
   |   AZ ap-south-1a                 AZ ap-south-1b        |
   |  +--------------------+        +--------------------+  |
   |  | public 10.20.0.0/20|        |public 10.20.16.0/20|  |  <- load balancers,
   |  +--------------------+        +--------------------+  |     worker nodes (default)
   |  +----------------------+      +----------------------+|
   |  |private 10.20.128.0/19|      |private 10.20.160.0/19||  <- no internet route;
   |  +----------------------+      +----------------------+|     ready for later
   |                [S3 gateway endpoint: free]             |
   +--------------------------------------------------------+
```

The private subnets are bigger (8,192 addresses vs 4,096) because in EKS every
pod gets its own IP address from the subnet, so the subnets that hold nodes can
fill up fast.

### The EKS tags

Each subnet carries tags that Kubernetes reads later, so we don't have to tell
it subnet IDs by hand:

- `kubernetes.io/role/elb = 1` on public subnets: "put internet-facing load
  balancers here".
- `kubernetes.io/role/internal-elb = 1` on private subnets: "put internal load
  balancers here".
- `kubernetes.io/cluster/librechat-eks-dev = shared`: "this subnet may be used by
  the cluster called librechat-eks-dev".

## 2. The big cost decision: where do the worker nodes live?

Worker nodes (the EC2 servers that run our pods) need to reach the internet or
AWS services to download container images, join the cluster, and so on. There
are three ways to give them that:

| Option | How | Extra cost (Mumbai, approx.) | Security |
|---|---|---|---|
| **A. Nodes in public subnets** (our default) | Nodes get a public IP and use the internet gateway. | ~USD 3.65/month per node for its public IPv4 address, and only while the node exists. | Fine for a portfolio. Security groups block all inbound traffic from the internet, so a public IP does not mean "open". |
| B. Nodes in private subnets + NAT gateway | A managed AWS "middleman" lets private servers go out to the internet. | ~USD 41/month per NAT gateway plus USD 0.056 per GB. | Most common in companies. |
| C. Nodes in private subnets + interface endpoints | Private doors straight to each AWS service (ECR, STS, EC2, EKS auth, logs...). | ~USD 8/month **each, per AZ**. Six of them in one AZ is ~USD 48/month. Still no general internet access. | Strictest. |

Our whole AWS budget is about USD 40 a month and the EKS control plane alone is
~USD 73 a month while it runs. Options B and C would each eat the budget by
themselves, so **we pick A**. It is a normal, accepted setup for dev and
learning clusters, and it is what the cost numbers allow.

Option C is built into the code but switched off. To try it later, list the
endpoints in `terraform/envs/dev/terraform.tfvars`:

```hcl
interface_endpoints = ["ecr.api", "ecr.dkr", "sts", "ec2", "eks-auth", "logs"]
```

They go in one AZ by default (`interface_endpoints_single_az = true` in the
module) to halve the cost. Remember they bill by the hour, so remove them again
when the cluster is down.

A cheaper middle ground for later is a small **NAT instance** (a tiny EC2 server
doing the NAT job, about USD 3 to 4 a month). The private route table is
exposed as an output so that can be added without changing the subnets.

### What costs money in this step

Nothing. VPCs, subnets, route tables, the internet gateway, and gateway
endpoints are all free. Costs start in the next step, when the EKS cluster and
nodes exist.

## 3. How this change reaches AWS

You never run `terraform apply` on your laptop for this. GitHub Actions does it.

1. **Pull request opened** → GitHub Actions runs checks (secret scan, `fmt`,
   `validate`, tflint, checkov), then `terraform plan` for `envs/dev` using the
   **read-only** plan role. The plan is posted as a comment on the PR.
2. **You read the plan comment.** For this PR it should say roughly
   `Plan: 15 to add, 0 to change, 0 to destroy.` and every line should start
   with `+` (create). A `-` (destroy) or `~` (change) on something you didn't
   expect means stop and ask.
3. **You merge the PR** → the workflow runs again on `main` and the **apply**
   job pauses with "Waiting for review".
4. **You approve it:** open the repository's **Actions** tab, click the newest
   `terraform` run, click **Review deployments**, tick `production`,
   **Approve and deploy**. Only then can the job use the apply role.
5. A minute or two later the network exists.

### If the plan job fails

| Error in the job log | What it means | Fix |
|---|---|---|
| `Credentials could not be loaded` or `Input required and not supplied: role-to-assume` | The `AWS_PLAN_ROLE_ARN` variable is missing. | GitHub repo → **Settings** → **Secrets and variables** → **Actions** → **Variables** tab → **New repository variable**: name `AWS_PLAN_ROLE_ARN`, value `arn:aws:iam::739275448192:role/librechat-eks-github-plan`. Then re-run the job. |
| `Not authorized to perform sts:AssumeRoleWithWebIdentity` | The role's trust rules don't match the identity GitHub sent. | The **show OIDC subject** step in the same job prints what GitHub sent (the `sub` line). Compare it with the trust policy in `terraform/bootstrap/github_oidc.tf`, and re-apply the bootstrap stack from your laptop after any change there. |
| Apply never waits for approval | The `production` environment has no required reviewer. | **Settings** → **Environments** → `production` → tick **Required reviewers**, add yourself, **Save protection rules**. |
| Apply fails with `role-to-assume` missing | `AWS_APPLY_ROLE_ARN` is missing on the environment. | **Settings** → **Environments** → `production` → **Environment variables** → **Add variable**: `AWS_APPLY_ROLE_ARN` = `arn:aws:iam::739275448192:role/librechat-eks-github-apply`. |

## 4. Check it in the AWS console

Sign in through your access portal, make sure the region (top right) is
**Asia Pacific (Mumbai)**, and open **VPC**:

- **Your VPCs**: `librechat-eks-dev`, CIDR `10.20.0.0/16`.
- **Subnets**: four `librechat-eks-dev-*` subnets, two public, two private, in
  `ap-south-1a` and `ap-south-1b`. Click one and open the **Tags** tab to see the
  Kubernetes tags.
- **Route tables**: `librechat-eks-dev-public` has a `0.0.0.0/0 → igw-...`
  route; `librechat-eks-dev-private` does not. Both have a `pl-... → vpce-...`
  route (that is the S3 endpoint).
- **Endpoints**: `librechat-eks-dev-s3`, type Gateway.

Or from PowerShell:

```powershell
$env:AWS_PROFILE = "librechat-admin"
aws sts get-caller-identity --query Account --output text   # must print 739275448192
aws ec2 describe-vpcs --filters Name=tag:Name,Values=librechat-eks-dev --region ap-south-1 --output table
aws ec2 describe-subnets --filters Name=tag:Project,Values=librechat-eks --region ap-south-1 --query "Subnets[].[Tags[?Key=='Name']|[0].Value,CidrBlock,AvailabilityZone]" --output table
```

## 5. Removing it

The network is free, so there is no need to tear it down when the cluster is
destroyed. If you ever want it gone, that will be done through a PR as well
(destroying the EKS cluster first, since it sits inside this VPC).

## Glossary

- **CIDR** (`10.20.0.0/16`): a way to write an IP address range. The smaller
  the number after the `/`, the bigger the range. `/16` = 65,536 addresses,
  `/19` = 8,192, `/20` = 4,096.
- **Module**: a reusable Terraform recipe (`modules/vpc`). Environments
  (`envs/dev`, later `envs/prod`) call it with their own settings.
- **State**: Terraform's record of what it has built, stored in the S3 bucket
  `librechat-eks-tfstate-739275448192` under `envs/dev/terraform.tfstate`.
- **Plan / apply**: plan shows what would change; apply makes the change.
