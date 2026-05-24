###############################################################################
# Module: keyvault
# Azure Key Vault with RBAC authorisation (not vault access policies)
# Integrates with AKS via the Secrets Store CSI Driver
###############################################################################

data "azurerm_client_config" "current" {}

resource "azurerm_key_vault" "main" {
  name                        = var.keyvault_name
  location                    = var.location
  resource_group_name         = var.resource_group_name
  tenant_id                   = data.azurerm_client_config.current.tenant_id
  sku_name                    = "standard"
  enable_rbac_authorization   = true    # Use RBAC instead of access policies
  soft_delete_retention_days  = 90
  purge_protection_enabled    = true    # Required for compliance

  network_acls {
    default_action             = "Deny"
    bypass                     = "AzureServices"
    ip_rules                   = var.allowed_ips
    virtual_network_subnet_ids = var.allowed_subnet_ids
  }

  tags = var.tags
}

# ── Secrets ────────────────────────────────────────────────────────────────────
resource "azurerm_key_vault_secret" "secrets" {
  for_each     = var.secrets
  name         = each.key
  value        = each.value
  key_vault_id = azurerm_key_vault.main.id

  # 1-year expiry – rotate before this date
  expiration_date = timeadd(timestamp(), "8760h")

  lifecycle {
    ignore_changes = [expiration_date]  # Prevent re-plan on every apply
  }
}

# ── RBAC: AKS kubelet reads secrets ───────────────────────────────────────────
resource "azurerm_role_assignment" "aks_kv_reader" {
  scope                = azurerm_key_vault.main.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = var.aks_kubelet_object_id
}

# ── Diagnostic settings ────────────────────────────────────────────────────────
resource "azurerm_monitor_diagnostic_setting" "kv" {
  name                       = "${var.keyvault_name}-diag"
  target_resource_id         = azurerm_key_vault.main.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log { category = "AuditEvent" }
  enabled_log { category = "AzurePolicyEvaluationDetails" }

  metric {
    category = "AllMetrics"
    enabled  = true
  }
}
