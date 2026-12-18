output "cluster_name" {
  value = azurerm_kubernetes_cluster.main.name
}

output "acr_login_server" {
  description = "Registry hostname for docker push/pull"
  value       = azurerm_container_registry.acr.login_server
}

output "get_credentials_command" {
  description = "Run this after apply to configure kubectl"
  value       = "az aks get-credentials --resource-group ${azurerm_kubernetes_cluster.main.resource_group_name} --name ${azurerm_kubernetes_cluster.main.name}"
}
