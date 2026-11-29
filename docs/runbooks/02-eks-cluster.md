# Runbook 02: The dev EKS cluster

Step 2 of the EKS environment: a Kubernetes cluster in the dev VPC from
[runbook 01](01-network.md).

Code: [`terraform/modules/eks/`](../../terraform/modules/eks/) (the recipe) and
[`terraform/envs/dev/main.tf`](../../terraform/envs/dev/main.tf) (the dev copy).

## What gets built

| Piece | File | What it does |
|---|---|---|
| Control plane | `cluster.tf` | Kubernetes API server run by AWS, version 1.36, public endpoint with IAM auth. USD 0.10/hour. |
| Node group | `nodes.tf` | 2 Spot `t3.medium`/`t3a.medium` servers (2 vCPU, 4 GiB each), Amazon Linux 2023, in the public subnets. |
| Add-ons | `addons.tf` | vpc-cni (with prefix delegation), kube-proxy, CoreDNS, EKS Pod Identity agent, EBS CSI driver. |
| Access | `access.tf` | Gives your SSO `AdministratorAccess` role cluster-admin. The GitHub apply role is admin as creator. |

Prefix delegation lifts the per-node pod limit of a `t3.medium` from 17 to
about 110, so CPU and memory, not IP addresses, decide how much fits.

## Cost while on (ap-south-1, approximate)

| Item | Per hour |
|---|---|
| EKS control plane | USD 0.10 |
| 2 Spot nodes | ~USD 0.03 |
| 2 x 20 GiB gp3 disks + 2 public IPv4 | ~USD 0.015 |
| **Total** | **~USD 0.145** |

Off costs nothing beyond the free VPC. 4 hours a day for 20 days is about
USD 12 a month.

## The on/off switch

`cluster_enabled` in Terraform is fed from the GitHub repository variable
`DEV_CLUSTER_ENABLED`. Unset or `false` = off.

**Switch on:**

1. GitHub repo, **Settings > Secrets and variables > Actions > Variables**:
   set `DEV_CLUSTER_ENABLED` to `true` (create it the first time).
2. **Actions > terraform > Run workflow** on `main`.
3. Approve the `production` deployment when asked. About 15 minutes.

**Switch off:** same steps with `false`. The cluster and nodes are deleted.
The VPC stays.

Before switching off in later phases, delete any LoadBalancer services and
PersistentVolumeClaims you don't need, or their AWS load balancers and EBS
volumes stay behind (and keep costing) after the cluster is gone.

## Connect kubectl (Windows PowerShell)

```powershell
$env:AWS_PROFILE = "librechat-admin"
aws sso login
aws sts get-caller-identity   # Account must be 739275448192
aws eks update-kubeconfig --region ap-south-1 --name librechat-eks-dev
kubectl get nodes
kubectl get pods -A
```

Install kubectl with `winget install -e --id Kubernetes.kubectl` if needed.
