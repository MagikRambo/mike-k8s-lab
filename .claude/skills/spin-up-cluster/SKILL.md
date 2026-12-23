---
name: spin-up-cluster
description: Spin up the mike-dev-aks AKS cluster after a tear-down by running the Spin up GitHub Actions workflow, then refresh the local kubeconfig and verify the cluster. Use when the user asks to spin up, start, bring back, or recreate the cluster, or when kubectl against mike-dev-aks fails with "no such host" or x509 errors after a tear-down.
---

# Spin up the mike-dev-aks cluster

The cluster is torn down every night at 06:00 UTC by the Tear Down workflow,
and can be torn down by hand. Spin up recreates it. This skill runs Spin up,
then fixes the local kubeconfig, which a rebuilt cluster always breaks.

> **Keep this file in sync.** The values below come from the files listed in
> [Facts this skill depends on](#facts-this-skill-depends-on). When a change
> touches one of those, update this skill in the same PR.

## Values

| Name | Value |
| --- | --- |
| GitHub repo | `MagikRambo/mike-k8s-lab` |
| Workflow file | `spin-up.yaml` (on `main`) |
| Resource group | `mike-dev-rg` |
| Cluster | `mike-dev-aks` |
| Kubeconfig context | `mike-dev-aks` (user `clusterUser_mike-dev-rg_mike-dev-aks`) |
| Expected node | 1 × `Standard_D4as_v5`, 32 GB OS disk |
| Container registry | `magikrambo` (survives tear-downs) |

## Steps

### 1. Check access

Both CLIs must be logged in. Running the workflow needs a GitHub account that
can run workflows in the repo.

```bash
gh auth status          # if not logged in, ask the user to run: ! gh auth login
az account show --query name -o tsv   # if this fails, ask the user to run: ! az login
```

If either fails, stop and ask the user to log in.

If `MagikRambo` isn't the active `gh` account, don't switch accounts. Run the
`gh` commands with `export GH_TOKEN=$(gh auth token -u MagikRambo)`.

### 2. Check whether the cluster is already up

```bash
az aks show -g mike-dev-rg -n mike-dev-aks --query "{state:provisioningState, power:powerState.code}" -o tsv 2>/dev/null
```

- `Succeeded Running`: the cluster is up. Skip to step 4 (kubeconfig).
- `ResourceNotFound` or no output: continue to step 3.
- Any other state (e.g. `Creating`, `Deleting`): a workflow is probably
  running. Check with `gh run list --repo MagikRambo/mike-k8s-lab --limit 5`
  and wait for it instead of starting another.

### 3. Run the Spin up workflow and wait for it

```bash
gh workflow run spin-up.yaml --repo MagikRambo/mike-k8s-lab --ref main
sleep 10
RUN_ID=$(gh run list --repo MagikRambo/mike-k8s-lab --workflow spin-up.yaml --event workflow_dispatch --limit 1 --json databaseId -q '.[0].databaseId')
gh run watch "$RUN_ID" --repo MagikRambo/mike-k8s-lab --exit-status --interval 30 > /dev/null
```

Creating the cluster takes about 5–10 minutes. Run the watch with a long
timeout (10 min) or in the background. The run fails unless the node reaches
`Ready`, so a green run means the cluster is usable.

If it fails, read the failed step's log:

```bash
gh run view "$RUN_ID" --repo MagikRambo/mike-k8s-lab --log-failed | tail -50
```

| Symptom in the log | Likely cause | What to do |
| --- | --- | --- |
| Run sits queued | Another Terraform Apply, Tear Down or Spin up holds the `terraform-apply` queue | Wait for it. Nothing to fix. |
| `state blob is already locked` | An earlier run died while holding the lock | Tell the user; don't force-unlock without asking |
| `QuotaExceeded` / `OperationNotAllowed` | vCPU quota (20 per family in East US) | `az vm list-usage -l eastus -o table` |
| `K8sVersionNotSupported` | `kubernetes_version` in the tfvars has left AKS support | `az aks get-versions -l eastus -o table`, then a PR to raise it |
| `SkuNotAvailable` | The VM size is restricted in the region | `az vm list-skus -l eastus --size <vm_size> -o table` |
| 1Password step fails | `OP_SERVICE_ACCOUNT_TOKEN` secret expired or the vault item moved | Tell the user |
| `Reconcile managed identity credential failed` ... `NotFound` | Azure created the new cluster seconds after deleting one with the same name (a change that replaces the cluster, e.g. `network_data_plane`). The cluster is left `Failed`, still billed, and not in Terraform state, so Spin up and Tear Down can't fix it | Confirm with `az aks show` that it's `Failed`, ask the user, then `az aks delete -g mike-dev-rg -n mike-dev-aks --yes`, wait about 5 minutes, and run Spin up again |
| Subscription disabled | Monthly Visual Studio credit spent (spending limit is on) | Nothing to fix until the next billing month; tell the user |

### 4. Refresh the kubeconfig

A rebuilt cluster always gets a new API server address (Azure adds a random
suffix to the DNS prefix), a new cluster CA, and new credentials. The old
kubeconfig entry fails with "no such host" or x509 errors. The entry names
stay the same because they come from the resource group and cluster names, so
`--overwrite-existing` swaps just those three entries and leaves every other
context alone.

```bash
az aks get-credentials --resource-group mike-dev-rg --name mike-dev-aks --overwrite-existing
```

This also makes `mike-dev-aks` the current context. Tell the user. They keep
many other contexts (work clusters, kind, colima) and may want to switch back.

### 5. Verify

```bash
kubectl --context mike-dev-aks get nodes -L node.kubernetes.io/instance-type
az aks show -g mike-dev-rg -n mike-dev-aks --query "agentPoolProfiles[].{vm:vmSize, osDisk:osDiskSizeGb, k8s:orchestratorVersion}" -o table
az role assignment list --scope "$(az acr show -n magikrambo --query id -o tsv)" --query "[].roleDefinitionName" -o tsv   # expect AcrPull
az acr repository list -n magikrambo -o tsv   # images survived the tear-down
```

Check the node size, disk and version against [Values](#values) and
`terraform/dev/mike-dev-aks.tfvars`.

### 6. Report to the user

Say what you did and what's still on them:

- The cluster is up, with the node size and Kubernetes version you saw.
- Their kubeconfig was refreshed, and `mike-dev-aks` is now the current context.
- **Apps aren't running yet.** The cluster is new, and apps deploy from their
  own repos (e.g. oura_health_app). This goes away once Argo CD (Layer 1 of
  `docs/platform-roadmap.md`) is in place. When that lands, replace this
  point with a check that Argo CD has synced.
- The cluster will be torn down again at 06:00 UTC.

## Facts this skill depends on

Update this skill when any of these change:

| Fact in this skill | Where it comes from |
| --- | --- |
| Workflow file name, trigger, steps, queue group | `.github/workflows/spin-up.yaml` |
| Nightly tear-down time; what survives a tear-down | `.github/workflows/tear-down.yaml` |
| Resource group, cluster name, VM size, OS disk, Kubernetes version | `terraform/dev/mike-dev-aks.tfvars` |
| Registry name; the AcrPull role; resources the cluster recreates | `terraform/main.tf` |
| Region and quota assumptions | `location` in the tfvars |
| Credentials loaded from 1Password | the `load-secrets-action` step in the workflows |
| Repo name | the git remote |
| Apps redeployed by hand | `docs/platform-roadmap.md` Layer 1 (Argo CD) |
