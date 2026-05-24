variable "cluster_name"             { type = string }
variable "location"                 { type = string }
variable "resource_group_name"      { type = string }
variable "dns_prefix"               { type = string }
variable "kubernetes_version"       { type = string; default = "1.29" }
variable "sku_tier"                 { type = string; default = "Standard" }
variable "system_node_count"        { type = number; default = 2 }
variable "system_vm_size"           { type = string; default = "Standard_D2s_v3" }
variable "app_vm_size"              { type = string; default = "Standard_D4s_v3" }
variable "app_node_min_count"       { type = number; default = 2 }
variable "app_node_max_count"       { type = number; default = 10 }
variable "log_analytics_workspace_id" { type = string }
variable "acr_id"                   { type = string }
variable "aad_admin_group_ids"      { type = list(string); default = [] }
variable "tags"                     { type = map(string); default = {} }
