# Runbook 05: the InfraHive image

Step 5 of the EKS environment: LibreChat rebranded as **InfraHive**, built as a
thin overlay on the official LibreChat image, stored in Amazon ECR and deployed
by Argo CD.

<p align="center"><img src="../../branding/logo.svg" width="120" alt="InfraHive logo"></p>

## The picture

```
branding/  (Dockerfile, logo, icons)
   │  pull request: build + check only
   │  merge to main: build + check + push           .github/workflows/image.yml
   ▼
Amazon ECR  infrahive/librechat:v0.8.9-<commit>      terraform/envs/dev/image_registry.tf
   │  (you put the tag in values.yaml in a PR, merge)
   ▼
Argo CD ──> Deployment librechat ──> node pulls the image from ECR
                                      (node role: AmazonEC2ContainerRegistryPullOnly)
```

## What is branded where

| What | Where | Needs a new image? |
|---|---|---|
| Logo, favicon, app icons | `branding/assets/` (from `branding/logo.svg`, `logo-square.svg`) | yes |
| Tab title before the app loads, "install as app" name | `branding/patch-dist.cjs` | yes |
| Sora heading font | `branding/assets/fonts/` (OFL licence) | yes |
| Login page layout, honeycomb background, amber halo | `branding/assets/infrahive.css` | yes |
| App name (tab, login page) | `APP_TITLE` in `gitops/apps/librechat/values.yaml` | no |
| Footer under the chat box | `CUSTOM_FOOTER` in `values.yaml` | no |
| Welcome heading; all colours (dark + light), heading font, login field size and corners | `interface:` (`theme`) in `gitops/apps/librechat/files/librechat.yaml` | no |

LibreChat is MIT licensed. The image keeps LibreChat's `/app/LICENSE`
unchanged (the CI check fails if it's missing) and the footer credits LibreChat.

## Costs

ECR storage is USD 0.10 per GB-month. Images share the ~1 GB LibreChat base
layers, which are stored once, and the lifecycle policy keeps only the newest
5 images (and deletes untagged leftovers after a day): about USD 0.10-0.30 a
month. Vulnerability scanning on push (basic) is free, and pulls from EKS in
the same region are free. The repository is always on; the cluster switch
doesn't touch it.

## First-time setup (once, after the PR that adds this is merged)

1. Approve the `terraform` workflow run on main. It creates the ECR repository
   and the push role `librechat-eks-github-image-push`.
2. Add a GitHub **repository variable** (Settings > Secrets and variables >
   Actions > Variables): `AWS_IMAGE_PUSH_ROLE_ARN` =
   `arn:aws:iam::739275448192:role/librechat-eks-github-image-push`
   (also in the Terraform output `image_push_role_arn`).
3. Actions > **image** > Run workflow (branch: main). (The run at merge time
   built the image but skipped the push with a warning, because the variable
   didn't exist yet.) This run pushes it.
4. Copy the image name from the run's summary page and open a PR that puts it
   in `gitops/apps/librechat/values.yaml` (`librechat.image`). Merge it. Argo CD
   rolls it out within about 3 minutes (if the cluster is on).

## Day to day: releasing a branding change

1. Change something in `branding/` in a PR. CI builds the image and checks it,
   without pushing.
2. Merge. CI pushes `v0.8.9-<first 7 characters of the merge commit>`.
3. Open a PR that changes the tag in `values.yaml`, merge, done.

Why the deploy is a separate PR and not automatic: Git stays the single record
of what runs, every rollout is a reviewed one-line diff, and a rollback is
"revert that PR". Tools like Argo CD Image Updater can automate the bump later;
it's not worth the extra moving part for a one-person project.

Changes to `values.yaml` or `librechat.yaml` alone (title, footer, welcome
text, colours) need no image build at all.

## Upgrading LibreChat

1. Pick a release on https://github.com/danny-avila/LibreChat/releases and read
   its notes (and `UPGRADING.md`).
2. Get its digest: on
   https://github.com/danny-avila/LibreChat/pkgs/container/librechat open the
   tag and copy the `sha256:...` digest of the multi-platform image.
3. Change both the tag and the digest on the `ARG LIBRECHAT_IMAGE=` line of
   `branding/Dockerfile`, and the `base.name` label. The PR build tells you if
   the branding still applies (look for `WARNING:` lines in the build step).
4. Merge, then bump `values.yaml` as above.

## Checking it (PowerShell)

```powershell
$env:AWS_PROFILE = "librechat-admin"
aws sts get-caller-identity --query Account --output text   # must say 739275448192

# Images in ECR, newest first
aws ecr describe-images --repository-name infrahive/librechat --region ap-south-1 `
  --query "reverse(sort_by(imageDetails,&imagePushedAt))[].[imageTags[0],imagePushedAt,imageSizeInBytes]" --output table

# Vulnerability scan summary of one image
aws ecr describe-image-scan-findings --repository-name infrahive/librechat --region ap-south-1 `
  --image-id imageTag=<tag> --query "imageScanFindings.findingSeverityCounts"

# Which image the cluster runs (cluster on)
kubectl -n librechat get deploy librechat -o jsonpath="{.spec.template.spec.containers[0].image}"
kubectl -n librechat rollout status deploy/librechat
```

Then open https://llm.infrahive.in in a private window: InfraHive logo on the
login page, "InfraHive" in the tab. A normal window may show the old icon until
the browser refreshes its cache; reload once or twice.

## When things go wrong

| Symptom | Cause | Fix |
|---|---|---|
| image workflow warns "AWS_IMAGE_PUSH_ROLE_ARN is not set" | first-time setup not done | step 2 above, then re-run |
| image workflow: "Not authorized to perform sts:AssumeRoleWithWebIdentity" | run not on main, or the Terraform apply hasn't happened | run on main; approve the terraform run |
| push: "tag invalid: The image tag ... already exists" | immutable tags | the workflow skips existing tags; if you see this, two runs raced; re-run |
| pod `ImagePullBackOff` | tag typo in values.yaml, or the image was deleted by the lifecycle policy | `kubectl -n librechat describe pod -l app.kubernetes.io/component=librechat`, fix the tag. The old pod keeps serving meanwhile (rolling update waits for the new one) |
| old LibreChat logo still shows | browser cache / service worker | private window, or hard reload (Ctrl+Shift+R) |
| colours back to LibreChat's grey | theme rejected | `kubectl -n librechat logs deploy/librechat \| Select-String theme` |

## The "Hive" look: theme vs stylesheet

Two layers, on purpose:

1. **Deployment theme** (`interface.theme` in `librechat.yaml`): LibreChat's
   official styling API. About 60 colour tokens per mode (page, sidebar, chat
   box, menus, borders, text, accents), plus heading font and login field
   sizing. Safe across upgrades; LibreChat validates it at start-up and falls
   back to its stock colours (with a log warning) if something is wrong.
   Changing it needs no image build.
2. **`branding/assets/infrahive.css`**: only what the theme can't express
   (login page layout, honeycomb background, Sora font files). It targets
   LibreChat's page structure, so after a LibreChat upgrade check the login
   page; a rule that stops matching just falls back to the plain themed look.

Checking a theme edit before merging (needs Node 22+ and a LibreChat checkout):
the theme validator is `collectThemeIssues` in
`packages/data-provider/src/theme.ts`.
