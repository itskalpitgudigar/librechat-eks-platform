# Runbook 03: Argo CD and the cluster add-ons

Step 3 of the EKS environment. Terraform installs **Argo CD** into the dev
cluster from [runbook 02](02-eks-cluster.md). Argo CD then installs everything
else from the [`gitops/`](../../gitops/) folder of this repository.

## Who installs what

| Piece | Installed by | Where it is defined |
|---|---|---|
| Argo CD | Terraform (Helm provider) | `terraform/modules/platform/argocd.tf`, `values/argocd.yaml` |
| The `root` Application | Terraform (argocd-apps chart) | `terraform/modules/platform/argocd.tf` |
| IAM roles for the add-ons (Pod Identity) | Terraform | `terraform/modules/platform/iam.tf` |
| AWS Load Balancer Controller | Argo CD | `gitops/root/templates/aws-load-balancer-controller.yaml` |
| External Secrets Operator | Argo CD | `gitops/root/templates/external-secrets.yaml` |
| `aws-secrets-manager` ClusterSecretStore | Argo CD | `gitops/root/templates/cluster-secret-store.yaml` |

The rule: anything that is an **AWS** resource (IAM roles, Pod Identity
associations) is Terraform. Anything that runs **inside Kubernetes** is Argo
CD, except Argo CD itself (something has to install the installer).

## App of apps

```
Terraform ──> Argo CD
          └─> Application "root"  ──watches──>  gitops/root/  (a small Helm chart)
                                                  ├─ Application aws-load-balancer-controller ──> eks-charts Helm chart
                                                  ├─ Application external-secrets             ──> external-secrets Helm chart
                                                  └─ ClusterSecretStore aws-secrets-manager
```

To add an add-on later, add a template under `gitops/root/templates/` and
merge. No Terraform run is needed; Argo CD picks it up within ~3 minutes.

## Memory budget

The nodes are 2 x 4 GiB. Requests of everything this phase adds:

| Component | CPU | Memory request / limit |
|---|---|---|
| Argo CD controller | 100m | 256Mi / 768Mi |
| Argo CD repo server | 50m | 128Mi / 512Mi |
| Argo CD server | 25m | 64Mi / 256Mi |
| Argo CD redis | 25m | 32Mi / 128Mi |
| Argo CD ApplicationSet | 10m | 32Mi / 128Mi |
| LB controller (1 replica) | 50m | 64Mi / 256Mi |
| External Secrets (3 pods) | 45m | 128Mi / 512Mi |
| **Total requested** | **~305m** | **~700Mi** |

## Open the Argo CD UI (Windows PowerShell 5.1)

```powershell
$env:AWS_PROFILE = "librechat-admin"
aws sso login
aws sts get-caller-identity   # Account must be 739275448192
aws eks update-kubeconfig --region ap-south-1 --name librechat-eks-dev

# 1. Get the admin password (stored base64-encoded in a Secret)
$b64 = kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}"
[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($b64))

# 2. Open a tunnel from your laptop to the Argo CD server (leave it running)
kubectl -n argocd port-forward svc/argocd-server 8080:80
```

Then browse to <http://localhost:8080>, user `admin`, the password from step 1.
Press Ctrl+C in PowerShell to close the tunnel.

Every switch-on creates a brand-new cluster, so the password is new each time.

## Check it worked

```powershell
kubectl -n argocd get applications          # root, aws-load-balancer-controller, external-secrets: Synced / Healthy
kubectl -n kube-system get deploy aws-load-balancer-controller
kubectl -n external-secrets get pods
kubectl get clustersecretstore aws-secrets-manager   # STATUS Valid, READY True
```

`READY True` on the ClusterSecretStore proves the Pod Identity chain works
end to end: ESO's pod got AWS credentials and could call Secrets Manager.

## Secrets naming

External Secrets may read **only** Secrets Manager secrets named
`librechat-eks/dev/*` (read-only). Create secrets under that prefix in phase 5.

## Switch-on and switch-off

**On** (`DEV_CLUSTER_ENABLED=true`, run workflow, approve). One apply now does,
in order: cluster, add-ons and nodes (~15 min), then Argo CD (~2-3 min), then
the root Application. Argo CD then installs the LB controller and External
Secrets by itself, a few minutes after the apply finishes. The
ClusterSecretStore may show sync errors for the first minute or two, until
External Secrets is running; Argo CD retries automatically.

**Off** (`false`). Terraform removes the root Application and Argo CD first
(while the cluster still exists), then the Pod Identity roles, then the
cluster and nodes. The LB controller and External Secrets are not uninstalled
one by one; they disappear with the cluster.

**Load balancers and switch-off:** LibreChat's ALB is made by Terraform
([runbook 04](04-librechat.md)), so switch-off deletes it automatically. If you
ever add a Kubernetes **Ingress** (or a Service of type LoadBalancer), the LB
controller makes that load balancer and Terraform doesn't know about it:
delete the Ingress first and wait for the load balancer to go away, otherwise
it is left behind in AWS and keeps costing money.

## Why the CI plan role can now read the argocd namespace

Helm keeps a record of each release as a Secret in its namespace, and every
`terraform plan` reads it to see what is installed. The plan role is
read-only in AWS, so it gets an EKS access entry with
`AmazonEKSAdminViewPolicy`, scoped to the `argocd` namespace only. It can
read, never change.

## Upgrading versions

- Argo CD: `argocd_chart_version` in `terraform/envs/dev/variables.tf`.
- LB controller / External Secrets: `targetRevision` in their file under
  `gitops/root/templates/`. For the LB controller, also refresh
  `terraform/modules/platform/policies/aws-load-balancer-controller.json`
  from the same release.
