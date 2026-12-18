# Values for the mike-dev-aks environment.
# Pass with: terraform plan -var-file=mike-dev-aks/mike-dev-aks.tfvars

resource_group_name = "mike-dev-rg"
location            = "East US"

cluster_name = "mike-dev-aks"
dns_prefix   = "mike-dev"

# Raise one minor version at a time (AKS can't skip minors).
kubernetes_version = "1.34"

node_count = 1
vm_size    = "Standard_B2s"

acr_name = "magikrambo"
acr_sku  = "Basic"

tags = {
  environment = "dev"
  managed_by  = "terraform"
}
