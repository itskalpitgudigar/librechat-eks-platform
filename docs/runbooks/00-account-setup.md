# Runbook 00: AWS account setup and Terraform bootstrap

One-time setup for a personal AWS account. About 45 minutes. Steps 1 to 3 are
console clicks only you can do; steps 4 to 7 can be run by you or by Claude on
your computer with your approval.

Region for everything: **ap-south-1 (Mumbai)**.

---

## 1. Lock down the root user (console, 10 min)

Sign in as root at https://console.aws.amazon.com/.

1. Top right account menu, **Security credentials**.
2. **Multi-factor authentication (MFA)**: assign a passkey/security key or an
   authenticator app. Add a second MFA device as a backup if you can.
3. **Access keys**: there must be none. Delete any that exist.
4. Account menu, **Account**:
   - **Alternate contacts**: fill in Billing, Operations and Security with your
     own email so AWS notices reach you.
   - **IAM user and role access to Billing information**: Edit, tick
     **Activate IAM Access**. Without this, your admin user cannot see costs.

After step 2 you use root only for account-level tasks, never day to day.

## 2. Create your admin user in IAM Identity Center (console, 10 min)

1. Switch the console region to **Asia Pacific (Mumbai)**.
2. Open **IAM Identity Center**, **Enable**. Pick the account instance
   (standalone account) if asked.
3. **Users**, **Add user**: your username and email. Accept the invite email and
   set a password.
4. **Settings**, **Authentication**, MFA: **Every time they sign in**, and allow
   authenticator apps and security keys. Register MFA on first sign-in.
5. **Permission sets**, **Create**: predefined `AdministratorAccess`, session
   duration 4 hours.
6. **AWS accounts**: tick your account, **Assign users or groups**, pick your
   user and the `AdministratorAccess` permission set.
7. Copy the **AWS access portal URL** from the Identity Center dashboard and
   bookmark it. Sign in there from now on.

## 3. Create the GitHub repository (GitHub, 5 min)

1. New **private** repository named `librechat-eks-platform`, empty (no README,
   no license). It can go public later after a final secrets scan.
2. **Settings, Environments, New environment** named `production`:
   - **Required reviewers**: add yourself.
   - **Deployment branches and tags**: Selected branches, add `main`.
3. Tell Claude the repository URL so the code can be pushed.

## 4. Install tools and sign in from the CLI (your computer, 10 min)

Install AWS CLI v2 and Terraform 1.10 or newer
(`brew install awscli terraform` on macOS, or the official installers).

```bash
aws configure sso
#   SSO session name:    librechat
#   SSO start URL:       <your access portal URL from step 2.7>
#   SSO region:          ap-south-1
#   Account / role:      your account / AdministratorAccess
#   Default region:      ap-south-1
#   Profile name:        librechat-admin

aws sso login --profile librechat-admin
export AWS_PROFILE=librechat-admin
aws sts get-caller-identity   # should show your account and the AdministratorAccess role
```

## 5. Apply the bootstrap stack (your computer, 5 min)

This creates the Terraform state bucket, the budget alerts, the cost anomaly
alert, and the two GitHub OIDC roles. It costs effectively nothing per month
(a few cents of S3).

```bash
cd terraform/bootstrap
cp terraform.tfvars.example terraform.tfvars
# edit terraform.tfvars: alert_email, github_owner, monthly_budget_usd

terraform init
terraform plan -out=tfplan     # read it: about 17 resources, nothing that bills hourly
terraform apply tfplan
terraform output
```

If the apply fails on `aws_ce_anomaly_monitor` with "Limit exceeded on
dimensional spend monitor creation", AWS already created a default per-service
monitor (only one is allowed). Find its ARN:

```bash
aws ce get-anomaly-monitors --query "AnomalyMonitors[].[MonitorName,MonitorArn,MonitorDimension]" --output table
```

Add `existing_anomaly_monitor_arn = "<that ARN>"` to `terraform.tfvars`, then
run `terraform plan -out=tfplan` and `terraform apply tfplan` again. Only the
anomaly subscription is created on the second run.

## 6. Move the bootstrap state into S3 (your computer, 2 min)

1. `terraform/bootstrap/versions.tf` already has the `backend "s3"` block for
   this account's bucket (`librechat-eks-tfstate-739275448192`). On a different
   account, change `bucket` to your `state_bucket` output. (For the very first
   apply on a fresh account, comment the block out.)
2. Run:

```bash
terraform init -migrate-state   # answer "yes"
terraform state list            # should list the bootstrap resources
```

3. Delete the local `terraform.tfstate` and `terraform.tfstate.backup` files.
   Never commit `terraform.tfvars` (it is git-ignored).

## 7. Give GitHub Actions the role ARNs (GitHub, 2 min)

These are not secrets, so they go in **variables**:

- **Settings, Secrets and variables, Actions, Variables, New repository
  variable**: `AWS_PLAN_ROLE_ARN` = the `github_plan_role_arn` output.
- **Settings, Environments, production, Environment variables**:
  `AWS_APPLY_ROLE_ARN` = the `github_apply_role_arn` output.

## 8. Limit LLM spend (provider consoles, 5 min)

Total LLM budget: USD 10 to 15 a month across the app and the agent.

- **Anthropic Console**: Settings, Limits, set a monthly spend limit. Create
  separate API keys for LibreChat and for the SRE agent.
- **OpenAI** (if used): Settings, Limits, set a monthly budget and hard limit.
- **Google AI Studio / Gemini** (if used): set a budget on the linked billing
  account.

Store keys only in a password manager for now. They go into AWS Secrets
Manager in Phase 2, never into git.

## 9. Optional security services, and their cost

| Service | Cost | Recommendation |
| --- | --- | --- |
| CloudTrail event history | Free, 90 days of management events | Already on, nothing to do |
| IAM Access Analyzer (external access) | Free | Turn on now in ap-south-1 |
| GuardDuty | 30-day free trial, then usage based | Turn on in Phase 3 for the demo, off when idle |
| Security Hub | 30-day free trial, then per check | Turn on in Phase 3 alongside GuardDuty |

---

## Done when

- [ ] Root has MFA and no access keys; you sign in through the access portal.
- [ ] `terraform output` shows the state bucket and both role ARNs.
- [ ] The budget `librechat-eks-monthly` is visible under **Billing, Budgets**.
- [ ] Bootstrap state lives in S3 (`terraform state list` works with no local
      `terraform.tfstate`).
- [ ] The first pull request on GitHub runs the `terraform` workflow green.

## What the bootstrap creates

| Resource | Purpose |
| --- | --- |
| S3 bucket `librechat-eks-tfstate-<account-id>` | Remote state for all stacks: versioned, encrypted, TLS only, public access blocked, native lock files |
| Budget `librechat-eks-monthly` | Email at 50%, 80%, 100% actual and 100% forecast of the monthly budget |
| Cost anomaly monitor + subscription | Daily email when a service's spend jumps by the threshold |
| GitHub OIDC provider | Lets GitHub Actions get short-lived AWS credentials |
| Role `librechat-eks-github-plan` | Read-only plus state access; used by pull requests and main |
| Role `librechat-eks-github-apply` | Admin minus guardrails; only from the protected `production` environment |

Guardrails on the apply role: it cannot create IAM users, access keys or
console passwords; cannot touch Organizations, account or billing settings;
cannot change the two GitHub roles or the state bucket's protections; and
cannot create regional resources outside ap-south-1 (us-east-1 is allowed for
global-service endpoints).
