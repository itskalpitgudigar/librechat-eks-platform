# Argo CD: the only thing Terraform installs inside Kubernetes.
#
# From here on, Argo CD installs everything else by reading YAML from this Git
# repository (the gitops/ folder) and making the cluster match it. To add or
# change cluster software you edit gitops/ and merge; Argo CD notices within
# about three minutes and applies it. Terraform is not involved.
#
# Two Helm releases:
#   1. argocd       - Argo CD itself (its pods, its CRDs such as Application).
#   2. argocd-root  - one Argo CD "Application" called root, pointing at
#                     gitops/root. That folder holds more Applications (the
#                     app-of-apps pattern), so root pulls in everything else.
# They are separate because the Application CRD must exist before Helm can
# create an Application.

resource "helm_release" "argocd" {
  name             = "argocd"
  namespace        = "argocd"
  create_namespace = true

  repository = "https://argoproj.github.io/argo-helm"
  chart      = "argo-cd"
  version    = var.argocd_chart_version

  # Our settings (small resource requests, no Dex, no notifications...).
  values = [file("${path.module}/values/argocd.yaml")]

  # Wait until every Argo CD pod is running before calling it done, so the
  # root Application below is only created once Argo CD can act on it.
  wait    = true
  timeout = 600
}

resource "helm_release" "argocd_root" {
  name      = "argocd-root"
  namespace = "argocd"

  repository = "https://argoproj.github.io/argo-helm"
  chart      = "argocd-apps"
  version    = var.argocd_apps_chart_version

  values = [yamlencode({
    applications = {
      root = {
        namespace = "argocd"
        project   = "default"

        # No finalizer on purpose: when the cluster is switched off, Terraform
        # deletes this release first, and the root Application must go away
        # instantly instead of waiting for Argo CD to clean up every app (the
        # whole cluster is about to be deleted anyway).
        finalizers = []

        source = {
          repoURL        = var.gitops_repo_url
          targetRevision = var.gitops_revision
          path           = var.gitops_path

          # gitops/root is a small Helm chart. These values are facts only
          # Terraform knows (or that change per cluster), so they are passed in
          # here instead of being hard-coded in Git.
          helm = {
            valuesObject = {
              repoURL        = var.gitops_repo_url
              targetRevision = var.gitops_revision
              clusterName    = var.cluster_name
              region         = var.region
              vpcId          = var.vpc_id
              # Settings for gitops/apps/librechat (phase 5): IDs of AWS
              # things Terraform made, such as the target group and disks.
              librechat = var.librechat_values
            }
          }
        }

        destination = {
          server    = "https://kubernetes.default.svc" # this same cluster
          namespace = "argocd"
        }

        syncPolicy = {
          automated = {
            prune    = true # an app deleted from gitops/root is removed from the cluster
            selfHeal = true # a manual change in the cluster is reverted to match Git
          }
          retry = {
            limit = -1 # keep retrying (with back-off) instead of giving up
            backoff = {
              duration    = "15s"
              factor      = 2
              maxDuration = "5m"
            }
          }
        }
      }
    }
  })]

  depends_on = [helm_release.argocd]
}
