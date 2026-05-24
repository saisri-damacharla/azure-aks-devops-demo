###############################################################################
# Environment root: prod
# Composes all modules for the prodelopment environment.
# State is stored remotely in Azure Blob Storage (see backend.tf).
###############################################################################

terraform {
  required_version = ">= 1.7"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.100"
    }
  }

  # Remote state – create storage account + container before first apply
  backend "azurerm" {
    resource_group_name  = "rg-tfstate"
    storage_account_name = "satfstateprod001"          # must be globally unique
    container_name       = "tfstate"
    key                  = "prod/terraform.tfstate"
  }
}

provider "azurerm" {
  features {
    key_vault {
      purge_soft_delete_on_destroy    = false
      recover_soft_deleted_key_vaults = true
    }
  }
}

# ── Resource group ─────────────────────────────────────────────────────────────
resource "azurerm_resource_group" "main" {
  name     = var.resource_group_name
  location = var.location
  tags     = local.tags
}

locals {
  tags = merge(var.tags, {
    environment = "prod"
    managed_by  = "terraform"
    project     = "azure-aks-prodops-demo"
  })
}

# ── Monitoring (must come first – AKS needs workspace ID) ─────────────────────
module "monitoring" {
  source = "../../modules/monitoring"

  workspace_name        = "law-aks-demo-prod"
  location              = var.location
  resource_group_name   = azurerm_resource_group.main.name
  retention_days        = 90
  aks_cluster_id        = module.aks.cluster_id
  alert_email_addresses = var.alert_email_addresses
  tags                  = local.tags
}

# ── ACR ───────────────────────────────────────────────────────────────────────
module "acr" {
  source = "../../modules/acr"

  acr_name                   = var.acr_name
  location                   = var.location
  resource_group_name        = azurerm_resource_group.main.name
  sku                        = "Standard"
  retention_days             = 14
  log_analytics_workspace_id = module.monitoring.workspace_id
  tags                       = local.tags
}

# ── AKS ───────────────────────────────────────────────────────────────────────
module "aks" {
  source = "../../modules/aks"

  cluster_name               = var.cluster_name
  location                   = var.location
  resource_group_name        = azurerm_resource_group.main.name
  dns_prefix                 = var.cluster_name
  kubernetes_version         = "1.29"
  sku_tier                   = "Standard"
  system_node_count          = 2
  system_vm_size             = "Standard_D2s_v3"
  app_vm_size                = "Standard_D2s_v3"
  app_node_min_count         = 1
  app_node_max_count         = 10
  log_analytics_workspace_id = module.monitoring.workspace_id
  acr_id                     = module.acr.acr_id
  aad_admin_group_ids        = var.aad_admin_group_ids
  tags                       = local.tags
}

# ── Key Vault ─────────────────────────────────────────────────────────────────
module "keyvault" {
  source = "../../modules/keyvault"

  keyvault_name              = var.keyvault_name
  location                   = var.location
  resource_group_name        = azurerm_resource_group.main.name
  aks_kubelet_object_id      = module.aks.kubelet_object_id
  log_analytics_workspace_id = module.monitoring.workspace_id
  secrets                    = var.secrets
  tags                       = local.tags
}

# ── Outputs ───────────────────────────────────────────────────────────────────
output "acr_login_server"   { value = module.acr.login_server }
output "aks_cluster_name"   { value = module.aks.cluster_name }
output "keyvault_uri"       { value = module.keyvault.vault_uri }
output "log_workspace_id"   { value = module.monitoring.workspace_id }
