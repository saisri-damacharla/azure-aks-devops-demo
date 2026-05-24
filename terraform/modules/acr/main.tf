###############################################################################
# Module: acr
# Azure Container Registry with geo-replication and vulnerability scanning
###############################################################################

resource "azurerm_container_registry" "main" {
  name                = var.acr_name
  resource_group_name = var.resource_group_name
  location            = var.location
  sku                 = var.sku          # "Basic" | "Standard" | "Premium"
  admin_enabled       = false            # Use managed identity; never use admin creds

  # Premium only: geo-replication for DR
  dynamic "georeplications" {
    for_each = var.sku == "Premium" ? var.replication_locations : []
    content {
      location                = georeplications.value
      zone_redundancy_enabled = true
    }
  }

  # Content trust (image signing) – Premium only
  trust_policy {
    enabled = var.sku == "Premium"
  }

  # Quarantine images pending vulnerability scan
  quarantine_policy_enabled = var.sku == "Premium"

  # Retention policy: auto-delete untagged manifests older than N days
  retention_policy {
    days    = var.retention_days
    enabled = true
  }

  tags = var.tags
}

# ── Diagnostic settings → Log Analytics ───────────────────────────────────────
resource "azurerm_monitor_diagnostic_setting" "acr" {
  name                       = "${var.acr_name}-diag"
  target_resource_id         = azurerm_container_registry.main.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log { category = "ContainerRegistryRepositoryEvents" }
  enabled_log { category = "ContainerRegistryLoginEvents" }

  metric {
    category = "AllMetrics"
    enabled  = true
  }
}
