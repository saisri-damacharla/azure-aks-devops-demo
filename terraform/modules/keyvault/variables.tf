variable "keyvault_name"              { type = string }
variable "location"                   { type = string }
variable "resource_group_name"        { type = string }
variable "aks_kubelet_object_id"      { type = string }
variable "log_analytics_workspace_id" { type = string }
variable "allowed_ips"                { type = list(string); default = [] }
variable "allowed_subnet_ids"         { type = list(string); default = [] }
variable "secrets"                    { type = map(string);  default = {}; sensitive = true }
variable "tags"                       { type = map(string);  default = {} }
