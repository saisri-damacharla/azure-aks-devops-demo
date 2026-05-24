variable "acr_name"                   { type = string }
variable "resource_group_name"        { type = string }
variable "location"                   { type = string }
variable "sku"                        { type = string; default = "Standard" }
variable "retention_days"             { type = number; default = 30 }
variable "replication_locations"      { type = list(string); default = [] }
variable "log_analytics_workspace_id" { type = string }
variable "tags"                       { type = map(string); default = {} }
