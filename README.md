# mike-k8s-lab

[![Terraform Plan](https://github.com/MagikRambo/mike-k8s-lab/actions/workflows/terraform-plan.yaml/badge.svg)](https://github.com/MagikRambo/mike-k8s-lab/actions/workflows/terraform-plan.yaml)
[![Terraform Apply](https://github.com/MagikRambo/mike-k8s-lab/actions/workflows/terraform-apply.yaml/badge.svg)](https://github.com/MagikRambo/mike-k8s-lab/actions/workflows/terraform-apply.yaml)

The platform behind my personal projects: an Azure Kubernetes Service (AKS)
cluster and container registry, managed entirely with Terraform and shipped
through GitHub Actions. Every change, including Kubernetes version upgrades,
goes through a pull request, a reviewed plan, and a gated apply.

Applications live in their own repos and deploy onto this cluster. The first
one is [oura_health_app](https://github.com/MagikRambo/oura_health_app).

## Architecture

```mermaid
flowchart LR
    dev[Pull request] --> plan[Terraform Plan<br/>workflow]
    plan -->|plan posted as PR comment| review[Review & merge]
    review --> apply[Terraform Apply<br/>workflow]
    apply -->|approval gate| prod[(production<br/>environment)]

    op[1Password<br/>service account] -.->|Azure SP credentials| plan
    op -.-> apply

    subgraph Azure
        state[(Storage account<br/>remote state + locking)]
        aks[AKS cluster<br/>mike-dev-aks]
        acr[Container registry<br/>magikrambo]
        acr -->|AcrPull| aks
    end

    prod --> aks
    plan <--> state
    apply <--> state
    app[App repos] -->|push images| acr
    app -->|kubectl apply| aks
```

## Repository layout

| Path | What it manages |
| --- | --- |
| `bootstrap/` | One-time foundation: the storage account for remote state, and the service principal GitHub Actions uses. Its credentials are written straight into 1Password, never into GitHub. |
| `terraform/` | The platform itself: resource group, AKS cluster, container registry, and the AcrPull role so the cluster can pull images. |
| `.github/workflows/` | CI/CD for the platform (below). |
| `.claude/skills/` | Claude Code skills, such as `spin-up-cluster` (runs Spin up, refreshes your kubeconfig, verifies the cluster). They repeat names and settings from this repo, so update them in the same PR when those change (see `CLAUDE.md`). |
| `docs/platform-roadmap.md` | Learning roadmap for what to add to the platform next. |

## How a change ships

1. **Open a PR** that changes `terraform/`.
2. **Terraform Plan** runs `fmt`, `validate` and `plan`, then posts the plan
   as a comment on the PR. It updates that one comment on every push.
3. **Merge** once the plan looks right.
4. **Terraform Apply** plans again against `main`. If nothing changed, it stops.
   Otherwise it encrypts the saved plan, waits for approval on the
   `production` environment, then applies that exact plan.

### Workflows

| Workflow | Trigger | Purpose |
| --- | --- | --- |
| Terraform Plan | PR to `main` touching `terraform/`, or manual | Plan and comment on the PR |
| Terraform Apply | Push to `main` touching `terraform/`, or manual | Gated apply of the saved plan |
| Spin up | Manual | Recreate the cluster after a tear-down |
| Tear Down | Nightly at 06:00 UTC, or manual | Destroy the cluster to save cost (keeps ACR, state and bootstrap) |
| Decommission | Manual | Destroy everything, including bootstrap |

## Upgrading Kubernetes

1. List the versions Azure offers:
   ```bash
   az aks get-versions --location eastus -o table
   ```
2. Set `kubernetes_version` in `terraform/dev/mike-dev-aks.tfvars`. Pin the current
   version first so the plan shows no change, then raise it one minor version
   at a time (AKS doesn't allow skipping minor versions).
3. Open a PR, review the plan, merge, and approve the apply.

The variable sets both the control plane and the node pool. Node upgrades use
surge capacity (`max_surge = 10%`), so workloads move to new nodes before old
ones drain.

## Design decisions

- **No long-lived cloud secrets in GitHub.** The only GitHub secret is a
  1Password service-account token. Azure credentials are loaded from
  1Password at runtime.
- **Apply exactly what was reviewed.** The apply job uses the saved plan from
  the same run instead of re-planning, and Terraform rejects it if state moved
  in between.
- **Encrypted plan artifacts.** A saved plan contains real state values, such
  as the cluster's admin kubeconfig, and artifacts in a public repo can be
  downloaded by any signed-in GitHub user. Plans are encrypted with AES-256
  (gpg) before upload. Decryption fails if the file is tampered with.
- **One apply at a time.** A concurrency group queues applies. Together with
  blob-lease state locking, this keeps two runs from racing on the same state.
- **Cost control.** The cluster is torn down every night and recreated on
  demand with Spin up, so a forgotten cluster can't use up the month's Azure
  credits. The tear-down removes only the cluster: ACR (and its images),
  remote state and the service principal in `bootstrap/` all survive it.
- **Safe node pool changes.** `temporary_name_for_rotation` lets Terraform
  rotate node pool settings such as VM size without recreating the cluster.

## First-time setup

1. Run `bootstrap/` locally once (`terraform init && terraform apply`) to
   create remote state and the CI service principal.
2. Add repo secrets:
   - `OP_SERVICE_ACCOUNT_TOKEN`: the 1Password service-account token
   - `TF_PLAN_ENCRYPTION_KEY`: any random value, for example
     `openssl rand -base64 32 | gh secret set TF_PLAN_ENCRYPTION_KEY`
3. Optionally set the `OP_VAULT_NAME` variable (defaults to `dev`).
4. In **Settings → Environments → production**, add a required reviewer.

## History

This repo was split out of
[oura_health_app](https://github.com/MagikRambo/oura_health_app) to keep
platform and application code apart. History for the platform files was kept,
and `MagikRambo/oura_health_app#N` references in old commits point to PRs in
that repo.
