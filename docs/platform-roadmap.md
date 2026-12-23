# Platform roadmap

A learning path for growing this cluster from a bare AKS cluster into a small
internal platform. Each layer builds on the one before it. Check items off as
they land.

## Where we are today

- One AKS cluster (`mike-dev-aks`) running Kubernetes 1.35, with a single
  `Standard_D4as_v5` node and Azure CNI Overlay with Cilium (see Step 0).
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

A B2s has 4 GB of memory, of which about 2.7 GB is left for pods, and the AKS
system pods and the app already request 1.2 GB of it and 61% of its CPU. The
full platform stack below needs roughly 4.5–7 GB and 1.5–2.5 more cores.

- [x] Change `vm_size` to `Standard_D4as_v5` (4 vCPU, 16 GB) in
      `terraform/dev/mike-dev-aks.tfvars`. That leaves about 12 GB for pods,
      enough for every layer below. It's not a B-series size on purpose:
      burstable VMs only guarantee part of their CPU, and the always-on
      controllers below (Prometheus, Argo CD, Kyverno) would use up the burst
      credits and get throttled. D4as_v5 costs about the same as a B4ms.
      `temporary_name_for_rotation` lets AKS swap the node size without
      recreating the cluster.
- [x] Shrink the node OS disk to 32 GB (`os_disk_size_gb`). The 128 GB default
      is billed as a Premium P10 (~$20/mo); 32 GB is a P4 (~$5/mo).
- [x] Tear the cluster down every night (the Tear Down workflow runs on a
      schedule) and bring it back with Spin up while you're working on it.
- [x] Decide on the network policy engine (Layer 5) now, because changing it
      later replaces the cluster: **Azure CNI powered by Cilium**
      (`network_data_plane` and `network_policy` set to `cilium` in
      `terraform/main.tf`). The cluster already ran Azure CNI Overlay, which
      Cilium builds on.
      - Free. Only the optional Advanced Container Networking Services add-on
        (Hubble UI, FQDN and L7 policies) is billed; leave it off.
      - Enforces standard Kubernetes `NetworkPolicy`, all Layer 5 needs, and
        replaces kube-proxy. Costs about 300–500 MB of node memory.
      - Rejected: Azure NPM (being retired) and Calico (more components for
        nothing extra here).

### Cost and credits

The subscription runs on Visual Studio credits with the spending limit on.
When the month's credit runs out, Azure disables the subscription until the
next billing month.

| | 24/7 | ~8 h on weekdays |
| --- | --- | --- |
| Node (D4as_v5) | ~$126 | ~$30 |
| Load balancer, 2 public IPs, OS and data disks | ~$34 | ~$8 |
| ACR (kept through tear-downs) | ~$5 | ~$5 |
| **Total** | **~$165** | **~$45** |

A fully built cluster left running costs more than even the $150 Enterprise
credit, so the nightly tear-down is required, not optional.

Things to plan around because the cluster is rebuilt often:

- **Let's Encrypt** (Layer 2) allows only 5 duplicate certificates per week.
  Use the staging issuer while experimenting.
- **Metrics and logs** (Layer 4) on in-cluster disks are lost on each
  tear-down.
- **Velero backups** (Layer 6) need a storage account outside `terraform/`,
  for example in `bootstrap/`, so they survive a tear-down.
- **Argo CD** (Layer 1) makes the rebuild cheap: Spin up brings back the
  cluster, and Argo CD brings back everything in it.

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
- [ ] **Network policies**: default-deny between namespaces. The engine is
      already in place (Cilium, chosen in Step 0), so this layer is only the
      `NetworkPolicy` manifests, delivered through Argo CD. Allow DNS
      (`kube-dns` in `kube-system`) in every default-deny namespace, or
      lookups break.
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
