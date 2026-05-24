output "cluster_id"             { value = azurerm_kubernetes_cluster.main.id }
output "cluster_name"           { value = azurerm_kubernetes_cluster.main.name }
output "kube_config_raw"        { value = azurerm_kubernetes_cluster.main.kube_config_raw; sensitive = true }
output "host"                   { value = azurerm_kubernetes_cluster.main.kube_config[0].host }
output "kubelet_object_id"      { value = azurerm_kubernetes_cluster.main.kubelet_identity[0].object_id }
output "node_resource_group"    { value = azurerm_kubernetes_cluster.main.node_resource_group }
output "oidc_issuer_url"        { value = azurerm_kubernetes_cluster.main.oidc_issuer_url }
