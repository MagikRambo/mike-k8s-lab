# Environment-specific values have no default, so a run without
# -var-file fails instead of silently using another environment's values.
# Set them in dev/mike-dev-aks.tfvars.

variable "resource_group_name" {
  description = "Resource group for the AKS cluster and ACR"
  type        = string
}

variable "location" {
  description = "Azure region (e.g. \"East US\")"
  type        = string
}

variable "cluster_name" {
  description = "Name of the AKS cluster"
  type        = string
}

variable "dns_prefix" {
  description = "DNS prefix for the AKS API server FQDN. Changing it recreates the cluster."
  type        = string
}

variable "kubernetes_version" {
  description = "AKS Kubernetes version for the control plane and default node pool (e.g. \"1.34\"). Null keeps whatever Azure picks. Upgrade one minor version at a time."
  type        = string
  default     = null

  validation {
    condition     = var.kubernetes_version == null || can(regex("^[0-9]+\\.[0-9]+(\\.[0-9]+)?$", var.kubernetes_version))
    error_message = "kubernetes_version must look like \"1.34\" or \"1.34.1\"."
  }
}

variable "node_count" {
  description = "Number of nodes in the default node pool"
  type        = number
  default     = 1

  validation {
    condition     = var.node_count >= 1
    error_message = "node_count must be at least 1."
  }
}

variable "vm_size" {
  description = "VM size for the default node pool (e.g. \"Standard_B2s\")"
  type        = string
  default     = "Standard_B2s"
}

variable "os_disk_size_gb" {
  description = "OS disk size in GB for each node. AKS defaults to 128 GB, billed as a Premium P10 disk (~$20/mo); 32 GB is a P4 (~$5/mo)."
  type        = number
  default     = 32

  validation {
    condition     = var.os_disk_size_gb >= 30
    error_message = "os_disk_size_gb must be at least 30."
  }
}

variable "acr_name" {
  description = "Azure Container Registry name. Must be globally unique, 5-50 alphanumeric characters."
  type        = string

  validation {
    condition     = can(regex("^[a-zA-Z0-9]{5,50}$", var.acr_name))
    error_message = "acr_name must be 5-50 alphanumeric characters."
  }
}

variable "acr_sku" {
  description = "Azure Container Registry SKU"
  type        = string
  default     = "Basic"

  validation {
    condition     = contains(["Basic", "Standard", "Premium"], var.acr_sku)
    error_message = "acr_sku must be Basic, Standard, or Premium."
  }
}

variable "tags" {
  description = "Tags applied to all resources"
  type        = map(string)
  default     = {}
}
