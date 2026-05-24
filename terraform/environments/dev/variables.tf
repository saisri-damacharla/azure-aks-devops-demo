variable "location"             { type = string; default = "australiaeast" }
variable "resource_group_name" { type = string }
variable "cluster_name"        { type = string }
variable "acr_name"            { type = string }
variable "keyvault_name"       { type = string }
variable "aad_admin_group_ids" { type = list(string); default = [] }
variable "alert_email_addresses" { type = list(string); default = [] }
variable "secrets"             { type = map(string);  default = {};  sensitive = true }
variable "tags"                { type = map(string);  default = {} }
