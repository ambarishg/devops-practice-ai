output "application_gateway_fqdn" {
  description = "Generated public FQDN on the Application Gateway public IP."
  value       = azurerm_public_ip.app_gateway.fqdn
}

output "app_service_default_hostname" {
  description = "Default hostname of the private App Service."
  value       = azurerm_linux_web_app.app.default_hostname
}

output "deployment_storage_account_name" {
  description = "Storage account reserved for App Service package deployment."
  value       = azurerm_storage_account.deployment.name
}

output "foundry_account_name" {
  description = "Microsoft Foundry account name."
  value       = azapi_resource.foundry_account.name
}

output "foundry_project_name" {
  description = "Microsoft Foundry project name."
  value       = azapi_resource.foundry_project.name
}

output "foundry_project_endpoint" {
  description = "Project-scoped endpoint used by the web application to call agents."
  value       = local.foundry_project_endpoint
}

output "agent_storage_account_name" {
  description = "Storage account dedicated to Foundry Agent Service file storage."
  value       = azurerm_storage_account.agent.name
}

output "agent_search_service_name" {
  description = "Azure AI Search service dedicated to Foundry Agent Service vector data."
  value       = azurerm_search_service.agent.name
}

output "agent_cosmosdb_account_name" {
  description = "Azure Cosmos DB account dedicated to Foundry Agent Service conversation storage."
  value       = azurerm_cosmosdb_account.agent.name
}

output "knowledge_store_search_service_name" {
  description = "Optional workload knowledge-store Azure AI Search service."
  value       = var.enable_knowledge_store_search ? azurerm_search_service.knowledge[0].name : null
}

output "jumpbox_private_ip" {
  description = "Private IP address assigned to the jump box VM."
  value       = azurerm_network_interface.jumpbox.private_ip_address
}
