# Values for the mike-dev-aks environment.
# Pass with: terraform plan -var-file=dev/mike-dev-aks.tfvars
# Names, VM size, OS disk, version and region are repeated in
# .claude/skills/spin-up-cluster/SKILL.md: update it when they change.

resource_group_name = "mike-dev-rg"
location            = "East US"

cluster_name = "mike-dev-aks"
dns_prefix   = "mike-dev"

# Raise one minor version at a time (AKS can't skip minors).
kubernetes_version = "1.35"

# 4 vCPU / 16 GB, sized for the platform stack in docs/platform-roadmap.md.
# Not B-series: always-on controllers would use up burst credits and get
# throttled. Costs ~$126/mo if left running 24/7, so rely on the nightly
# tear-down.
node_count      = 1
vm_size         = "Standard_D4as_v5"
os_disk_size_gb = 32

acr_name = "magikrambo"
acr_sku  = "Basic"

tags = {
  environment = "dev"
  managed_by  = "terraform"
}
