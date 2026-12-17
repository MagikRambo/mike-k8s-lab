variable "resource_group_name" {
  description = "Resource group for the AKS cluster"
  default     = "mike-dev-rg"
}

variable "location" {
  description = "Azure region"
  default     = "East US"
}

variable "cluster_name" {
  description = "Name of the AKS cluster"
  default     = "mike-dev-aks"
}

variable "acr_resource_group_name" {
  description = "Resource group that contains your ACR (magikrambo). Defaults to resource_group_name if left blank."
  default     = ""
}

variable "kubernetes_version" {
  description = "AKS Kubernetes version for the control plane and default node pool (e.g. \"1.31\"). Null keeps whatever Azure picks. Upgrade one minor version at a time."
  type        = string
  default     = null
}
