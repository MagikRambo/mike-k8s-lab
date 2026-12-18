# Platform roadmap

A learning path for growing this cluster from a bare AKS cluster into a small
internal platform. Each layer builds on the one before it. Check items off as
they land.

## Where we are today

- One AKS cluster (`mike-dev-aks`) running Kubernetes 1.35, with a single
  `Standard_B2s` node.
- Terraform manages the resource group, cluster, container registry (ACR), and
  the role that lets the cluster pull images. GitHub Actions runs plan and
  apply, with credentials loaded from 1Password.
- App repos deploy their own workloads by pushing to the cluster.
- `oidc_issuer_enabled = true` is already set, which is the first half of
  workload identity.

## Guiding principle

**Terraform owns the cloud resources. GitOps owns everything inside the cluster.**

| Terraform (`terraform/`) | GitOps (`platform/`, managed by Argo CD) |
| --- | --- |
| Cluster, node pools, networking | Gateway controller, cert-manager, external-dns |
| Managed identities, role assignments | External Secrets Operator |
| DNS zones, ACR, Key Vault | Monitoring stack, policies |
| Installing Argo CD itself (once) | App deployments |

Keeping this line clean avoids two tools fighting over the same resource.

## Step 0: Make room

A B2s has 4 GB of memory, of which about 2.8 GB is left for pods, and the AKS
system pods already use a big part of that. A typical platform stack needs
roughly 2–4 GB more.

- [ ] Change `vm_size` to `Standard_B4ms` (16 GB) in
      `terraform/dev/mike-dev-aks.tfvars`, **or** set `node_count = 2`.
      `temporary_name_for_rotation` lets AKS swap the node size without
      recreating the cluster.
- [ ] Keep using the tear-down and spin-up workflows to control cost: run the
      cluster only while you're working on it.

## Layer 1: GitOps

**Argo CD** (or Flux). A controller inside the cluster pulls the desired state
from Git and fixes drift. Everything after this layer is installed *through*
it, so the whole platform is declared in Git.

- [ ] Install Argo CD from Terraform with a `helm_release`. That's the only
      thing Terraform installs inside the cluster.
- [ ] Add a `platform/` folder and an "app of apps" root Application that
      points at it.
- [ ] Move app deployments from push-based CI in each app repo to Argo CD
      Applications.

**You learn:** where Terraform's job ends and GitOps begins, reconciliation,
and catching drift.

## Layer 2: Traffic in

- [ ] **Gateway API** with **Envoy Gateway** or **Traefik**. Gateway API is the
      modern replacement for Ingress. Avoid starting new work on
      `ingress-nginx`: the Kubernetes project retired it in 2026.
- [ ] **cert-manager**: free, automatically renewed TLS certificates from
      Let's Encrypt.
- [ ] **external-dns**: creates DNS records (Azure DNS, Cloudflare, etc.) from
      your Gateway routes.

**You learn:** how a request reaches a pod, TLS, and DNS automation. The
result is a real HTTPS URL for your app.

## Layer 3: Secrets and identity

- [ ] **Workload Identity**: add `workload_identity_enabled = true` to the
      cluster in Terraform so pods can sign in to Azure without stored
      secrets.
- [ ] **External Secrets Operator** with the **1Password** provider, so app
      secrets come from the same place as your CI secrets.
- [ ] Keep secrets out of Git entirely: only `ExternalSecret` references are
      committed.

**You learn:** sign-in without stored credentials, and how secrets get into
the cluster.

## Layer 4: Observability

Start with metrics and dashboards. You can't fix what you can't see.

- [ ] **Metrics**: Prometheus and Grafana via `kube-prometheus-stack`. It's
      the industry standard but heavy (about 1–2 GB). Lighter options:
      VictoriaMetrics, or Azure Managed Prometheus, billed by usage.
- [ ] **Alerts**: a few that matter (node memory pressure, pods restarting
      over and over, certificates about to expire).
- [ ] **Logs**: Loki, or Azure Container Insights.
- [ ] **Traces**: an OpenTelemetry Collector, once your apps send traces.

**You learn:** the three main kinds of telemetry (metrics, logs, traces), and
alerts that matter instead of noise.

## Layer 5: Security and policy

- [ ] **Pod Security Admission**: built into Kubernetes; turn it on with
      namespace labels (start in `warn` mode, then `enforce`).
- [ ] **Kyverno** policies, for example:
  - no `:latest` image tags
  - every pod sets CPU and memory requests and limits
  - images must come from `magikrambo.azurecr.io`
- [ ] **Network policies**: default-deny between namespaces. This needs a
      network policy engine (e.g. Azure CNI powered by Cilium), set in
      Terraform's `network_profile`. ⚠️ Changing it **recreates the cluster**,
      so decide early.
- [ ] **Trivy Operator**: scans running images for known vulnerabilities.

**You learn:** guardrails written as code, and least privilege between
workloads.

## Layer 6: Scaling and resilience

- [ ] **Cluster autoscaler**: `auto_scaling_enabled`, `min_count`,
      `max_count` on the node pool in Terraform.
- [ ] **HPA** (Horizontal Pod Autoscaler) for workloads, and **KEDA** (an AKS
      add-on) for event-driven scaling, including scaling to zero.
- [ ] **Separate node pools**: a small `system` pool for AKS components, and a
      `user` pool for apps.
- [ ] **Automatic patching**: `automatic_channel_upgrade = "patch"` and
      `node_os_channel_upgrade = "NodeImage"`, with a maintenance window.
      Minor-version upgrades still go through PRs (see the README).
- [ ] **Velero**: backs up cluster resources and volumes, and you practice
      restoring from it.

**You learn:** running the cluster like production. It scales, heals itself,
and can be recovered from a backup.

## Layer 7: Developer experience (later)

Only worth building once layers 1–5 are solid.

- [ ] **Backstage** (or a lighter catalog): a developer portal.
- [ ] Templates for new apps, with Argo CD Application, Gateway route, and
      ExternalSecret already set up.
- [ ] Preview environments for each pull request.

**You learn:** treating the platform as a product for the developers who use
it.

## Summary

| Step | What to add | What you learn |
| --- | --- | --- |
| 0 | Bigger node | Sizing for the platform's own workloads |
| 1 | Argo CD installed by Terraform, `platform/` folder | Where Terraform's job ends and GitOps begins |
| 2 | Envoy Gateway, cert-manager, external-dns | Getting a real HTTPS URL for your app |
| 3 | Workload Identity, External Secrets with 1Password | Keeping secrets out of Git |
| 4 | Prometheus/Grafana (or lighter), alerts, logs | Metrics, dashboards, alerts |
| 5 | Pod Security, Kyverno, network policies, Trivy | Enforcing guardrails |
| 6 | Autoscaling, node pools, auto-patching, Velero | Running it like production |
| 7 | Backstage, templates, preview environments | Platform as a product |
