variable "subscription_id" {
  description = "Azure subscription ID used for the baseline deployment."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group that will contain the baseline deployment."
  type        = string
  default     = "rg-microsoft-foundry-baseline"
}

variable "location" {
  description = "Primary Azure region for the deployment."
  type        = string
  default     = "eastus2"
}

variable "base_name" {
  description = "Short 6-8 character suffix used to generate mostly unique names."
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9]{6,8}$", var.base_name))
    error_message = "base_name must be 6-8 lowercase alphanumeric characters."
  }
}

variable "tags" {
  description = "Common tags applied to every resource that supports tags."
  type        = map(string)
  default = {
    architecture = "baseline-microsoft-foundry"
    managed_by   = "terraform"
  }
}

variable "custom_domain_name" {
  description = "Optional public custom domain fronted by Application Gateway. Leave null to use the public IP or generated FQDN."
  type        = string
  default     = null
  nullable    = true
}

variable "app_gateway_listener_certificate_base64" {
  description = "Optional base64-encoded PFX payload for TLS termination at Application Gateway. Leave null to deploy an HTTP listener."
  type        = string
  default     = null
  nullable    = true
  sensitive   = true
}

variable "jumpbox_admin_username" {
  description = "Local administrator name for the private jump box."
  type        = string
  default     = "vmadmin"
}

variable "jumpbox_admin_password" {
  description = "Local administrator password for the private jump box."
  type        = string
  sensitive   = true
}

variable "publish_file_name" {
  description = "Optional application package name expected in the deployment storage account's deploy container."
  type        = string
  default     = null
  nullable    = true
}

variable "enable_ddos_protection" {
  description = "Deploy Azure DDoS Protection and attach it to the workload VNet."
  type        = bool
  default     = true
}

variable "enable_knowledge_store_search" {
  description = "Deploy the optional workload knowledge-store Azure AI Search service and its private endpoint."
  type        = bool
  default     = true
}

variable "debug_user_object_id" {
  description = "Optional Entra object ID that receives extra read or troubleshooting access."
  type        = string
  default     = null
  nullable    = true
}

variable "foundry_portal_user_object_id" {
  description = "Optional Entra object ID that receives Foundry User access on the Foundry account."
  type        = string
  default     = null
  nullable    = true
}

variable "foundry_model_name" {
  description = "Model name deployed into Microsoft Foundry for the agent runtime."
  type        = string
  default     = "gpt-4.1"
}

variable "foundry_model_version" {
  description = "Model version deployed into Microsoft Foundry."
  type        = string
  default     = "2025-04-14"
}

variable "foundry_model_sku_name" {
  description = "Deployment SKU used for the model inside Microsoft Foundry."
  type        = string
  default     = "DataZoneStandard"
}

variable "foundry_model_capacity" {
  description = "Capacity assigned to the model deployment."
  type        = number
  default     = 50
}
