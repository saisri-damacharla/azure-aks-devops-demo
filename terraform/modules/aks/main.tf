###############################################################################
# Module: aks
# Provisions an Azure Kubernetes Service cluster with:
#   - System and user node pools
#   - Managed identity (no service principal)
#   - RBAC + Azure AD integration
#   - Container Insights add-on
###############################################################################

terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.100"
    }
  }
}

# ── Cluster ───────────────────────────────────────────────────────────────────
resource "azurerm_kubernetes_cluster" "main" {
  name                = var.cluster_name
  location            = var.location
  resource_group_name = var.resource_group_name
  dns_prefix          = var.dns_prefix
  kubernetes_version  = var.kubernetes_version
  sku_tier            = var.sku_tier   # "Free" | "Standard" | "Premium"

  # Managed identity – no client secret rotation required
  identity {
    type = "SystemAssigned"
  }

  # System node pool (critical workloads: coredns, metrics-server, etc.)
  default_node_pool {
    name                = "system"
    node_count          = var.system_node_count
    vm_size             = var.system_vm_size
    os_disk_size_gb     = 128
    type                = "VirtualMachineScaleSets"
    only_critical_addons_enabled = true   # taint: CriticalAddonsOnly=true:NoSchedule

    upgrade_settings {
      max_surge = "33%"
    }

    tags = var.tags
  }

  # Azure AD RBAC integration
  azure_active_directory_role_based_access_control {
    managed                = true
    azure_rbac_enabled     = true
    admin_group_object_ids = var.aad_admin_group_ids
  }

  # Container Insights (Log Analytics)
  oms_agent {
    log_analytics_workspace_id = var.log_analytics_workspace_id
  }

  # Key Vault secrets provider (for workload identity secret injection)
  key_vault_secrets_provider {
    secret_rotation_enabled  = true
    secret_rotation_interval = "2m"
  }

  network_profile {
    network_plugin    = "azure"
    network_policy    = "azure"
    load_balancer_sku = "standard"
    outbound_type     = "loadBalancer"
  }

  maintenance_window_auto_upgrade {
    frequency   = "Weekly"
    interval    = 1
    duration    = 4
    day_of_week = "Sunday"
    start_time  = "02:00"
    utc_offset  = "+00:00"
  }

  tags = var.tags
}

# ── User node pool (application workloads) ─────────────────────────────────────
resource "azurerm_kubernetes_cluster_node_pool" "app" {
  name                  = "apppool"
  kubernetes_cluster_id = azurerm_kubernetes_cluster.main.id
  vm_size               = var.app_vm_size
  node_count            = var.app_node_min_count
  min_count             = var.app_node_min_count
  max_count             = var.app_node_max_count
  enable_auto_scaling   = true
  os_disk_size_gb       = 128
  mode                  = "User"

  node_labels = {
    "workload" = "application"
  }

  tags = var.tags
}

# ── ACR pull RBAC ──────────────────────────────────────────────────────────────
# Grant the cluster's kubelet identity permission to pull from ACR
resource "azurerm_role_assignment" "acr_pull" {
  scope                = var.acr_id
  role_definition_name = "AcrPull"
  principal_id         = azurerm_kubernetes_cluster.main.kubelet_identity[0].object_id
}
