# librechat-eks-platform

A production-grade deployment of [LibreChat](https://github.com/danny-avila/LibreChat)
(a self-hosted multi-model chat app) on AWS EKS, built with Terraform, Helm,
Argo CD and GitHub Actions. It is the platform an AI SRE agent (separate repo)
watches, diagnoses and helps fix.

> Status: **Phase 0 done** (guardrails and bootstrap). Dev network
> ([runbook 01](docs/runbooks/01-network.md)), dev EKS cluster
> ([runbook 02](docs/runbooks/02-eks-cluster.md)), and Argo CD with the AWS
> Load Balancer Controller and External Secrets
> ([runbook 03](docs/runbooks/03-argocd.md)), and LibreChat with MongoDB and
> Meilisearch at https://llm.infrahive.in ([runbook 04](docs/runbooks/04-librechat.md)).

## Layout

```
terraform/
  bootstrap/      one-time: state bucket, budget + anomaly alerts, GitHub OIDC roles (applied by hand)
  modules/vpc/    VPC, subnets over 2 AZs, internet gateway, S3 endpoint, optional interface endpoints
  modules/eks/    EKS control plane, Spot node group, managed add-ons, access entries
  modules/platform/  Argo CD (Helm) + Pod Identity IAM for the add-ons Argo CD installs
  modules/alb/    public ALB, target group and DNS record for LibreChat (deleted with the cluster)
  envs/dev/       dev environment, where faults are injected (switchable on/off)
  envs/prod/      prod environment, the LibreChat I actually use (Phase 2)
gitops/root/      app-of-apps chart Argo CD syncs: LB controller, External Secrets, ClusterSecretStore, LibreChat app
gitops/apps/librechat/  our chart for LibreChat + MongoDB + Meilisearch (official images)
.github/workflows terraform.yml: gitleaks, fmt, validate, tflint, checkov, plan on PR, gated apply on main
docs/runbooks/    operational runbooks: 00-account-setup.md ... 04-librechat.md
```

Coming in later phases: a branded LibreChat image, observability
stack, SLOs, DR drill reports and postmortems.

## How changes reach AWS

1. Open a pull request. CI scans for secrets, runs `terraform fmt`, `validate`,
   tflint and checkov, then posts `terraform plan` for each environment as a PR
   comment, using a **read-only** role via GitHub OIDC.
2. Merge to `main`. The apply job waits in the protected `production`
   environment until a reviewer approves, then assumes the apply role.
3. No long-lived AWS keys exist anywhere: not in GitHub, not on laptops.

## Cost controls

Built for a personal account on a budget of about USD 40 a month:

- EKS runs in focused stretches and is destroyed when idle; most Kubernetes work
  happens on a local kind cluster for free.
- Budget alerts at 50/80/100% and Cost Anomaly Detection from day one.
- Graviton Spot nodes via Karpenter, no NAT gateway (nodes in public subnets
  behind security groups; a NAT instance or VPC endpoints are opt-in), one
  shared load balancer.

## Getting started

Follow [docs/runbooks/00-account-setup.md](docs/runbooks/00-account-setup.md).

## Local checks

```bash
pip install pre-commit && pre-commit install
pre-commit run --all-files
```
