# librechat-eks-platform

A production-grade deployment of [LibreChat](https://github.com/danny-avila/LibreChat)
(a self-hosted multi-model chat app) on AWS EKS, built with Terraform, Helm,
Argo CD and GitHub Actions. It is the platform an AI SRE agent (separate repo)
watches, diagnoses and helps fix.

> Status: **Phase 0 done** (guardrails and bootstrap). **EKS build step 1:** the
> dev network (VPC), see [runbook 01](docs/runbooks/01-network.md).

## Layout

```
terraform/
  bootstrap/      one-time: state bucket, budget + anomaly alerts, GitHub OIDC roles (applied by hand)
  modules/vpc/    VPC, subnets over 2 AZs, internet gateway, S3 endpoint, optional interface endpoints
  modules/        eks, iam, ecr ... (next steps)
  envs/dev/       dev environment, where faults are injected (network so far)
  envs/prod/      prod environment, the LibreChat I actually use (Phase 2)
.github/workflows terraform.yml: gitleaks, fmt, validate, tflint, checkov, plan on PR, gated apply on main
docs/runbooks/    operational runbooks: 00-account-setup.md, 01-network.md
```

Coming in later phases: `charts/` (Helm), `gitops/` (Argo CD apps), observability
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
