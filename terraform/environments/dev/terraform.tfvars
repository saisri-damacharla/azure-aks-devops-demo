# ── dev environment variable values ──────────────────────────────────────────
# Replace placeholder values with your own before running terraform apply.

location             = "australiaeast"
resource_group_name  = "rg-aks-demo-dev"
cluster_name         = "aks-demo-dev"
acr_name             = "acrdemodev001"          # Must be globally unique, alphanumeric only
keyvault_name        = "kv-demo-dev-001"        # Must be globally unique

aad_admin_group_ids  = []                        # Add your AAD group object IDs
alert_email_addresses = ["ops-team@example.com"]

tags = {
  owner       = "platform-team"
  cost-centre = "engineering"
}

# secrets are supplied via pipeline variable group (never commit real values)
# secrets = {
#   "database-connection-string" = "..."
# }
