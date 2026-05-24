# ── prod environment variable values ─────────────────────────────────────────
location             = "australiaeast"
resource_group_name  = "rg-aks-demo-prod"
cluster_name         = "aks-demo-prod"
acr_name             = "acrdemo001"             # Must be globally unique
keyvault_name        = "kv-demo-prod-001"

aad_admin_group_ids  = []
alert_email_addresses = ["ops-team@example.com", "on-call@example.com"]

tags = {
  owner       = "platform-team"
  cost-centre = "engineering"
  criticality = "high"
}
