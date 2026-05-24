###############################################################################
# Module: monitoring
# Log Analytics Workspace + Azure Monitor action group + alert rules
###############################################################################

resource "azurerm_log_analytics_workspace" "main" {
  name                = var.workspace_name
  location            = var.location
  resource_group_name = var.resource_group_name
  sku                 = "PerGB2018"
  retention_in_days   = var.retention_days   # 30–730

  tags = var.tags
}

# Enable Container Insights solution
resource "azurerm_log_analytics_solution" "container_insights" {
  solution_name         = "ContainerInsights"
  location              = var.location
  resource_group_name   = var.resource_group_name
  workspace_resource_id = azurerm_log_analytics_workspace.main.id
  workspace_name        = azurerm_log_analytics_workspace.main.name

  plan {
    publisher = "Microsoft"
    product   = "OMSGallery/ContainerInsights"
  }
}

# ── Action group (email + webhook) ────────────────────────────────────────────
resource "azurerm_monitor_action_group" "ops" {
  name                = "${var.workspace_name}-ops-ag"
  resource_group_name = var.resource_group_name
  short_name          = "OpsAlert"

  dynamic "email_receiver" {
    for_each = var.alert_email_addresses
    content {
      name          = "email-${email_receiver.key}"
      email_address = email_receiver.value
    }
  }

  tags = var.tags
}

# ── Metric alert: Pod restart loop ────────────────────────────────────────────
resource "azurerm_monitor_metric_alert" "pod_restarts" {
  name                = "aks-pod-restart-loop"
  resource_group_name = var.resource_group_name
  scopes              = [var.aks_cluster_id]
  description         = "Fires when a container has restarted more than 5 times in 5 minutes (CrashLoopBackOff pattern)"
  severity            = 2   # Warning
  frequency           = "PT5M"
  window_size         = "PT5M"
  enabled             = true

  criteria {
    metric_namespace = "Microsoft.ContainerService/managedClusters"
    metric_name      = "kube_pod_container_status_restarts_total"
    aggregation      = "Total"
    operator         = "GreaterThan"
    threshold        = 5
  }

  action {
    action_group_id = azurerm_monitor_action_group.ops.id
  }

  tags = var.tags
}

# ── Metric alert: Node CPU > 85% ─────────────────────────────────────────────
resource "azurerm_monitor_metric_alert" "node_cpu" {
  name                = "aks-node-cpu-high"
  resource_group_name = var.resource_group_name
  scopes              = [var.aks_cluster_id]
  description         = "Node CPU utilisation sustained above 85% for 10 minutes"
  severity            = 2
  frequency           = "PT5M"
  window_size         = "PT10M"
  enabled             = true

  criteria {
    metric_namespace = "Microsoft.ContainerService/managedClusters"
    metric_name      = "node_cpu_usage_percentage"
    aggregation      = "Average"
    operator         = "GreaterThan"
    threshold        = 85
  }

  action {
    action_group_id = azurerm_monitor_action_group.ops.id
  }

  tags = var.tags
}

# ── Metric alert: Node memory > 90% ──────────────────────────────────────────
resource "azurerm_monitor_metric_alert" "node_memory" {
  name                = "aks-node-memory-high"
  resource_group_name = var.resource_group_name
  scopes              = [var.aks_cluster_id]
  description         = "Node memory utilisation sustained above 90% for 10 minutes"
  severity            = 1   # Critical
  frequency           = "PT5M"
  window_size         = "PT10M"
  enabled             = true

  criteria {
    metric_namespace = "Microsoft.ContainerService/managedClusters"
    metric_name      = "node_memory_rss_percentage"
    aggregation      = "Average"
    operator         = "GreaterThan"
    threshold        = 90
  }

  action {
    action_group_id = azurerm_monitor_action_group.ops.id
  }

  tags = var.tags
}
