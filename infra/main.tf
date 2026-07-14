locals {
  foundry_project_json = jsondecode(azapi_resource.foundry_project.output)
  foundry_project_endpoint = try(
    local.foundry_project_json.properties.endpoints["AI Foundry API"],
    null,
  )
  foundry_project_internal_id = try(local.foundry_project_json.properties.internalId, null)
  foundry_project_internal_guid = local.foundry_project_internal_id == null ? null : lower(join("-", [
    substr(local.foundry_project_internal_id, 0, 8),
    substr(local.foundry_project_internal_id, 8, 4),
    substr(local.foundry_project_internal_id, 12, 4),
    substr(local.foundry_project_internal_id, 16, 4),
    substr(local.foundry_project_internal_id, 20, 12),
  ]))
}

resource "azurerm_resource_group" "baseline" {
  name     = local.rg_name
  location = var.location
  tags     = var.tags
}

resource "azurerm_log_analytics_workspace" "baseline" {
  name                = local.log_analytics_name
  location            = azurerm_resource_group.baseline.location
  resource_group_name = azurerm_resource_group.baseline.name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  tags                = var.tags
}

resource "azurerm_application_insights" "baseline" {
  name                = local.monitoring_name
  location            = azurerm_resource_group.baseline.location
  resource_group_name = azurerm_resource_group.baseline.name
  workspace_id        = azurerm_log_analytics_workspace.baseline.id
  application_type    = "web"
  tags                = var.tags
}

resource "azurerm_network_ddos_protection_plan" "baseline" {
  count               = var.enable_ddos_protection ? 1 : 0
  name                = local.ddos_plan_name
  location            = azurerm_resource_group.baseline.location
  resource_group_name = azurerm_resource_group.baseline.name
  tags                = var.tags
}

resource "azurerm_virtual_network" "baseline" {
  name                = "vnet-workload"
  location            = azurerm_resource_group.baseline.location
  resource_group_name = azurerm_resource_group.baseline.name
  address_space       = [local.vnet_cidr]
  tags                = var.tags

  dynamic "ddos_protection_plan" {
    for_each = var.enable_ddos_protection ? [1] : []
    content {
      id     = azurerm_network_ddos_protection_plan.baseline[0].id
      enable = true
    }
  }
}

resource "azurerm_subnet" "app_service" {
  name                 = "snet-appServicePlan"
  resource_group_name  = azurerm_resource_group.baseline.name
  virtual_network_name = azurerm_virtual_network.baseline.name
  address_prefixes     = [local.app_service_subnet_cidr]

  delegation {
    name = "webapps"

    service_delegation {
      name = "Microsoft.Web/serverFarms"
    }
  }
}

resource "azurerm_subnet" "app_gateway" {
  name                 = "snet-appGateway"
  resource_group_name  = azurerm_resource_group.baseline.name
  virtual_network_name = azurerm_virtual_network.baseline.name
  address_prefixes     = [local.app_gateway_subnet_cidr]
}

resource "azurerm_subnet" "private_endpoints" {
  name                                          = "snet-privateEndpoints"
  resource_group_name                           = azurerm_resource_group.baseline.name
  virtual_network_name                          = azurerm_virtual_network.baseline.name
  address_prefixes                              = [local.private_endpoint_subnet_cidr]
  private_endpoint_network_policies             = "Enabled"
  private_link_service_network_policies_enabled = true
}

resource "azurerm_subnet" "build_agents" {
  name                 = "snet-buildAgents"
  resource_group_name  = azurerm_resource_group.baseline.name
  virtual_network_name = azurerm_virtual_network.baseline.name
  address_prefixes     = [local.build_agents_subnet_cidr]
}

resource "azurerm_subnet" "bastion" {
  name                 = "AzureBastionSubnet"
  resource_group_name  = azurerm_resource_group.baseline.name
  virtual_network_name = azurerm_virtual_network.baseline.name
  address_prefixes     = [local.bastion_subnet_cidr]
}

resource "azurerm_subnet" "jumpbox" {
  name                 = "snet-jumpBoxes"
  resource_group_name  = azurerm_resource_group.baseline.name
  virtual_network_name = azurerm_virtual_network.baseline.name
  address_prefixes     = [local.jumpbox_subnet_cidr]
}

resource "azurerm_subnet" "agents" {
  name                 = "snet-agentsEgress"
  resource_group_name  = azurerm_resource_group.baseline.name
  virtual_network_name = azurerm_virtual_network.baseline.name
  address_prefixes     = [local.agent_subnet_cidr]

  delegation {
    name = "agentruntime"

    service_delegation {
      name = "Microsoft.App/environments"
    }
  }
}

resource "azurerm_subnet" "firewall" {
  name                 = "AzureFirewallSubnet"
  resource_group_name  = azurerm_resource_group.baseline.name
  virtual_network_name = azurerm_virtual_network.baseline.name
  address_prefixes     = [local.firewall_subnet_cidr]
}

resource "azurerm_route_table" "egress" {
  name                          = local.route_table_name
  location                      = azurerm_resource_group.baseline.location
  resource_group_name           = azurerm_resource_group.baseline.name
  bgp_route_propagation_enabled = false
  tags                          = var.tags
}

resource "azurerm_private_dns_zone" "zones" {
  for_each            = local.dns_zones
  name                = each.value
  resource_group_name = azurerm_resource_group.baseline.name
  tags                = var.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "zones" {
  for_each              = local.dns_zones
  name                  = each.key
  resource_group_name   = azurerm_resource_group.baseline.name
  private_dns_zone_name = azurerm_private_dns_zone.zones[each.key].name
  virtual_network_id    = azurerm_virtual_network.baseline.id
  registration_enabled  = false
  tags                  = var.tags
}

resource "azurerm_public_ip" "firewall" {
  name                = local.firewall_public_ip_name
  location            = azurerm_resource_group.baseline.location
  resource_group_name = azurerm_resource_group.baseline.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

resource "azurerm_firewall_policy" "baseline" {
  name                     = local.firewall_policy_name
  location                 = azurerm_resource_group.baseline.location
  resource_group_name      = azurerm_resource_group.baseline.name
  sku                      = "Standard"
  threat_intelligence_mode = "Alert"
  tags                     = var.tags
}

resource "azurerm_firewall_policy_rule_collection_group" "baseline" {
  name               = "DefaultRuleCollectionGroup"
  firewall_policy_id = azurerm_firewall_policy.baseline.id
  priority           = 200

  network_rule_collection {
    name     = "jumpbox-egress"
    priority = 1000
    action   = "Allow"

    rule {
      name                  = "allow-jumpbox-any"
      protocols             = ["Any"]
      source_addresses      = [local.jumpbox_subnet_cidr]
      destination_addresses = ["*"]
      destination_ports     = ["*"]
    }
  }

  application_rule_collection {
    name     = "agent-egress"
    priority = 1100
    action   = "Allow"

    rule {
      name              = "allow-agent-https"
      source_addresses  = [local.agent_subnet_cidr, local.build_agents_subnet_cidr]
      destination_fqdns = ["*"]

      protocols {
        type = "Https"
        port = 443
      }
    }
  }
}

resource "azurerm_firewall" "baseline" {
  name                = local.firewall_name
  location            = azurerm_resource_group.baseline.location
  resource_group_name = azurerm_resource_group.baseline.name
  sku_name            = "AZFW_VNet"
  sku_tier            = "Standard"
  firewall_policy_id  = azurerm_firewall_policy.baseline.id
  tags                = var.tags

  ip_configuration {
    name                 = "configuration"
    subnet_id            = azurerm_subnet.firewall.id
    public_ip_address_id = azurerm_public_ip.firewall.id
  }
}

resource "azurerm_route" "default_to_firewall" {
  name                   = "default-to-firewall"
  resource_group_name    = azurerm_resource_group.baseline.name
  route_table_name       = azurerm_route_table.egress.name
  address_prefix         = "0.0.0.0/0"
  next_hop_type          = "VirtualAppliance"
  next_hop_in_ip_address = azurerm_firewall.baseline.ip_configuration[0].private_ip_address
}

resource "azurerm_subnet_route_table_association" "egress" {
  for_each = {
    private_endpoints = azurerm_subnet.private_endpoints.id
    build_agents      = azurerm_subnet.build_agents.id
    jumpbox           = azurerm_subnet.jumpbox.id
    agents            = azurerm_subnet.agents.id
  }

  subnet_id      = each.value
  route_table_id = azurerm_route_table.egress.id
}

resource "azurerm_public_ip" "bastion" {
  name                = local.bastion_public_ip_name
  location            = azurerm_resource_group.baseline.location
  resource_group_name = azurerm_resource_group.baseline.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

resource "azurerm_bastion_host" "baseline" {
  name                = local.bastion_name
  location            = azurerm_resource_group.baseline.location
  resource_group_name = azurerm_resource_group.baseline.name
  tags                = var.tags

  ip_configuration {
    name                 = "configuration"
    subnet_id            = azurerm_subnet.bastion.id
    public_ip_address_id = azurerm_public_ip.bastion.id
  }
}

resource "azurerm_network_interface" "jumpbox" {
  name                = "nic-${local.jumpbox_name}"
  location            = azurerm_resource_group.baseline.location
  resource_group_name = azurerm_resource_group.baseline.name
  tags                = var.tags

  ip_configuration {
    name                          = "primary"
    subnet_id                     = azurerm_subnet.jumpbox.id
    private_ip_address_allocation = "Dynamic"
  }
}

resource "azurerm_windows_virtual_machine" "jumpbox" {
  name                = "vm-${local.jumpbox_name}"
  location            = azurerm_resource_group.baseline.location
  resource_group_name = azurerm_resource_group.baseline.name
  size                = "Standard_D2s_v3"
  admin_username      = var.jumpbox_admin_username
  admin_password      = var.jumpbox_admin_password
  network_interface_ids = [
    azurerm_network_interface.jumpbox.id,
  ]
  provision_vm_agent         = true
  allow_extension_operations = true
  patch_mode                 = "AutomaticByOS"
  tags                       = var.tags

  os_disk {
    name                 = "osdisk-${local.jumpbox_name}"
    caching              = "ReadWrite"
    storage_account_type = "Premium_LRS"
  }

  source_image_reference {
    publisher = "MicrosoftWindowsServer"
    offer     = "WindowsServer"
    sku       = "2022-datacenter-azure-edition"
    version   = "latest"
  }

  boot_diagnostics {}
}

resource "azurerm_storage_account" "deployment" {
  name                              = local.deployment_storage_name
  resource_group_name               = azurerm_resource_group.baseline.name
  location                          = azurerm_resource_group.baseline.location
  account_tier                      = "Standard"
  account_replication_type          = "ZRS"
  account_kind                      = "StorageV2"
  public_network_access_enabled     = false
  shared_access_key_enabled         = false
  allow_nested_items_to_be_public   = false
  cross_tenant_replication_enabled  = false
  default_to_oauth_authentication   = true
  min_tls_version                   = "TLS1_2"
  infrastructure_encryption_enabled = false
  tags                              = var.tags
}

resource "azurerm_storage_container" "deployment" {
  name                  = "deploy"
  storage_account_id    = azurerm_storage_account.deployment.id
  container_access_type = "private"
}

resource "azurerm_storage_account" "agent" {
  name                              = local.foundry_storage_name
  resource_group_name               = azurerm_resource_group.baseline.name
  location                          = azurerm_resource_group.baseline.location
  account_tier                      = "Standard"
  account_replication_type          = "GZRS"
  account_kind                      = "StorageV2"
  public_network_access_enabled     = false
  shared_access_key_enabled         = false
  allow_nested_items_to_be_public   = false
  cross_tenant_replication_enabled  = false
  default_to_oauth_authentication   = true
  min_tls_version                   = "TLS1_2"
  infrastructure_encryption_enabled = false
  tags                              = var.tags
}

resource "azurerm_key_vault" "baseline" {
  name                            = local.key_vault_name
  location                        = azurerm_resource_group.baseline.location
  resource_group_name             = azurerm_resource_group.baseline.name
  tenant_id                       = data.azurerm_client_config.current.tenant_id
  sku_name                        = "standard"
  purge_protection_enabled        = true
  soft_delete_retention_days      = 7
  public_network_access_enabled   = false
  rbac_authorization_enabled      = true
  enabled_for_deployment          = true
  enabled_for_template_deployment = true
  tags                            = var.tags

  network_acls {
    bypass         = "AzureServices"
    default_action = "Deny"
  }
}

resource "azurerm_key_vault_secret" "gateway_certificate" {
  count = local.app_gateway_tls_enabled ? 1 : 0

  name         = local.key_vault_cert_secret_name
  value        = var.app_gateway_listener_certificate_base64
  key_vault_id = azurerm_key_vault.baseline.id
  content_type = "application/x-pkcs12"
}

resource "azurerm_user_assigned_identity" "app_service" {
  name                = local.app_service_identity_name
  resource_group_name = azurerm_resource_group.baseline.name
  location            = azurerm_resource_group.baseline.location
  tags                = var.tags
}

resource "azurerm_user_assigned_identity" "app_gateway" {
  name                = local.app_gateway_identity_name
  resource_group_name = azurerm_resource_group.baseline.name
  location            = azurerm_resource_group.baseline.location
  tags                = var.tags
}

resource "azurerm_user_assigned_identity" "foundry_project" {
  name                = local.foundry_project_identity_name
  resource_group_name = azurerm_resource_group.baseline.name
  location            = azurerm_resource_group.baseline.location
  tags                = var.tags
}

resource "azurerm_search_service" "agent" {
  name                          = local.search_name
  resource_group_name           = azurerm_resource_group.baseline.name
  location                      = azurerm_resource_group.baseline.location
  sku                           = "standard"
  replica_count                 = 3
  partition_count               = 1
  public_network_access_enabled = false
  local_authentication_enabled  = false
  tags                          = var.tags

  identity {
    type = "SystemAssigned"
  }
}

resource "azurerm_search_service" "knowledge" {
  count = var.enable_knowledge_store_search ? 1 : 0

  name                          = local.knowledge_search_name
  resource_group_name           = azurerm_resource_group.baseline.name
  location                      = azurerm_resource_group.baseline.location
  sku                           = "standard"
  replica_count                 = 1
  partition_count               = 1
  public_network_access_enabled = false
  local_authentication_enabled  = false
  tags                          = var.tags

  identity {
    type = "SystemAssigned"
  }
}

resource "azurerm_cosmosdb_account" "agent" {
  name                             = local.cosmos_name
  location                         = azurerm_resource_group.baseline.location
  resource_group_name              = azurerm_resource_group.baseline.name
  offer_type                       = "Standard"
  kind                             = "GlobalDocumentDB"
  public_network_access_enabled    = false
  local_authentication_enabled     = false
  analytical_storage_enabled       = false
  free_tier_enabled                = false
  multiple_write_locations_enabled = false
  automatic_failover_enabled       = false
  minimal_tls_version              = "Tls12"
  tags                             = var.tags

  consistency_policy {
    consistency_level = "Session"
  }

  backup {
    type = "Continuous"
    tier = "Continuous7Days"
  }

  geo_location {
    location          = azurerm_resource_group.baseline.location
    failover_priority = 0
    zone_redundant    = true
  }
}

resource "azurerm_private_endpoint" "deployment_storage" {
  name                = "pe-web-app-storage"
  location            = azurerm_resource_group.baseline.location
  resource_group_name = azurerm_resource_group.baseline.name
  subnet_id           = azurerm_subnet.private_endpoints.id
  tags                = var.tags

  private_service_connection {
    name                           = "web-app-storage"
    private_connection_resource_id = azurerm_storage_account.deployment.id
    subresource_names              = ["blob"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "web-app-storage"
    private_dns_zone_ids = [azurerm_private_dns_zone.zones["blob"].id]
  }
}

resource "azurerm_private_endpoint" "agent_storage" {
  name                = "pe-ai-agent-storage"
  location            = azurerm_resource_group.baseline.location
  resource_group_name = azurerm_resource_group.baseline.name
  subnet_id           = azurerm_subnet.private_endpoints.id
  tags                = var.tags

  private_service_connection {
    name                           = "ai-agent-storage"
    private_connection_resource_id = azurerm_storage_account.agent.id
    subresource_names              = ["blob"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "ai-agent-storage"
    private_dns_zone_ids = [azurerm_private_dns_zone.zones["blob"].id]
  }
}

resource "azurerm_private_endpoint" "key_vault" {
  name                = "pe-key-vault"
  location            = azurerm_resource_group.baseline.location
  resource_group_name = azurerm_resource_group.baseline.name
  subnet_id           = azurerm_subnet.private_endpoints.id
  tags                = var.tags

  private_service_connection {
    name                           = "key-vault"
    private_connection_resource_id = azurerm_key_vault.baseline.id
    subresource_names              = ["vault"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "key-vault"
    private_dns_zone_ids = [azurerm_private_dns_zone.zones["key_vault"].id]
  }
}

resource "azurerm_private_endpoint" "search" {
  name                = "pe-ai-agent-search"
  location            = azurerm_resource_group.baseline.location
  resource_group_name = azurerm_resource_group.baseline.name
  subnet_id           = azurerm_subnet.private_endpoints.id
  tags                = var.tags

  private_service_connection {
    name                           = "ai-agent-search"
    private_connection_resource_id = azurerm_search_service.agent.id
    subresource_names              = ["searchService"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "ai-agent-search"
    private_dns_zone_ids = [azurerm_private_dns_zone.zones["search"].id]
  }
}

resource "azurerm_private_endpoint" "cosmos" {
  name                = "pe-ai-agent-threads"
  location            = azurerm_resource_group.baseline.location
  resource_group_name = azurerm_resource_group.baseline.name
  subnet_id           = azurerm_subnet.private_endpoints.id
  tags                = var.tags

  private_service_connection {
    name                           = "ai-agent-cosmosdb"
    private_connection_resource_id = azurerm_cosmosdb_account.agent.id
    subresource_names              = ["Sql"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "ai-agent-cosmosdb"
    private_dns_zone_ids = [azurerm_private_dns_zone.zones["cosmos"].id]
  }
}

resource "azurerm_private_endpoint" "knowledge_store" {
  count = var.enable_knowledge_store_search ? 1 : 0

  name                = "pe-knowledge-store"
  location            = azurerm_resource_group.baseline.location
  resource_group_name = azurerm_resource_group.baseline.name
  subnet_id           = azurerm_subnet.private_endpoints.id
  tags                = var.tags

  private_service_connection {
    name                           = "knowledge-store"
    private_connection_resource_id = azurerm_search_service.knowledge[0].id
    subresource_names              = ["searchService"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "knowledge-store"
    private_dns_zone_ids = [azurerm_private_dns_zone.zones["search"].id]
  }
}

resource "azapi_resource" "foundry_account" {
  type      = "Microsoft.CognitiveServices/accounts@2026-03-01"
  name      = local.foundry_name
  location  = azurerm_resource_group.baseline.location
  parent_id = azurerm_resource_group.baseline.id
  tags      = var.tags

  response_export_values    = ["*"]
  schema_validation_enabled = false

  body = {
    kind = "AIServices"
    sku = {
      name = "S0"
    }
    identity = {
      type = "SystemAssigned"
    }
    properties = {
      allowProjectManagement = true
      customSubDomainName    = local.foundry_name
      disableLocalAuth       = true
      publicNetworkAccess    = "Disabled"
      networkAcls = {
        bypass              = "None"
        defaultAction       = "Deny"
        ipRules             = []
        virtualNetworkRules = []
      }
      networkInjections = [
        {
          scenario                   = "agent"
          subnetArmId                = azurerm_subnet.agents.id
          useMicrosoftManagedNetwork = false
        }
      ]
    }
  }
}

resource "azapi_resource" "foundry_model" {
  type      = "Microsoft.CognitiveServices/accounts/deployments@2025-06-01"
  name      = local.foundry_model_name
  parent_id = azapi_resource.foundry_account.id

  schema_validation_enabled = false
  response_export_values    = ["*"]

  body = {
    sku = {
      name     = var.foundry_model_sku_name
      capacity = var.foundry_model_capacity
    }
    properties = {
      model = {
        format  = "OpenAI"
        name    = var.foundry_model_name
        version = var.foundry_model_version
      }
      versionUpgradeOption = "NoAutoUpgrade"
      raiPolicyName        = "Microsoft.DefaultV2"
    }
  }

  depends_on = [azapi_resource.foundry_account]
}

resource "azapi_resource" "foundry_project" {
  type      = "Microsoft.CognitiveServices/accounts/projects@2026-05-15-preview"
  name      = local.foundry_project_name
  parent_id = azapi_resource.foundry_account.id
  location  = azurerm_resource_group.baseline.location
  tags      = var.tags

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.foundry_project.id]
  }

  schema_validation_enabled = false
  response_export_values    = ["*"]

  body = {
    properties = {
      displayName = "Chat with Internet Data"
      description = "Baseline Microsoft Foundry chat project."
    }
  }

  depends_on = [azapi_resource.foundry_model]
}

resource "azapi_resource" "foundry_account_capability_host" {
  type      = "Microsoft.CognitiveServices/accounts/capabilityHosts@2026-05-15-preview"
  name      = local.project_account_cap_host
  parent_id = azapi_resource.foundry_account.id

  schema_validation_enabled = false
  response_export_values    = ["*"]

  body = {
    properties = {
      capabilityHostKind = "Agents"
    }
  }

  depends_on = [azapi_resource.foundry_project]
}

resource "azurerm_private_endpoint" "foundry" {
  name                = "pe-foundry"
  location            = azurerm_resource_group.baseline.location
  resource_group_name = azurerm_resource_group.baseline.name
  subnet_id           = azurerm_subnet.private_endpoints.id
  tags                = var.tags

  private_service_connection {
    name                           = "aifoundry"
    private_connection_resource_id = azapi_resource.foundry_account.id
    subresource_names              = ["account"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name = "aifoundry"
    private_dns_zone_ids = [
      azurerm_private_dns_zone.zones["foundry"].id,
      azurerm_private_dns_zone.zones["openai"].id,
      azurerm_private_dns_zone.zones["cognitive"].id,
    ]
  }

  depends_on = [azapi_resource.foundry_model]
}

resource "azurerm_role_assignment" "app_gateway_kv" {
  scope              = azurerm_key_vault.baseline.id
  role_definition_id = local.key_vault_secrets_user_role_definition_id
  principal_id       = azurerm_user_assigned_identity.app_gateway.principal_id
}

resource "azurerm_role_assignment" "app_service_deployment_storage" {
  scope              = azurerm_storage_account.deployment.id
  role_definition_id = local.storage_blob_data_reader_role_id
  principal_id       = azurerm_user_assigned_identity.app_service.principal_id
}

resource "azurerm_role_assignment" "app_service_foundry" {
  scope              = azapi_resource.foundry_account.id
  role_definition_id = local.foundry_user_role_definition_id
  principal_id       = azurerm_user_assigned_identity.app_service.principal_id
}

resource "azurerm_role_assignment" "project_search_index_contributor" {
  scope              = azurerm_search_service.agent.id
  role_definition_id = local.search_index_data_contributor_role_id
  principal_id       = azurerm_user_assigned_identity.foundry_project.principal_id
}

resource "azurerm_role_assignment" "project_search_service_contributor" {
  scope              = azurerm_search_service.agent.id
  role_definition_id = local.search_service_contributor_role_id
  principal_id       = azurerm_user_assigned_identity.foundry_project.principal_id
}

resource "azurerm_role_assignment" "project_storage_blob_contributor" {
  scope              = azurerm_storage_account.agent.id
  role_definition_id = local.storage_blob_data_contributor_role_id
  principal_id       = azurerm_user_assigned_identity.foundry_project.principal_id
}

resource "azurerm_role_assignment" "project_storage_blob_owner" {
  scope              = azurerm_storage_account.agent.id
  role_definition_id = local.storage_blob_data_owner_role_id
  principal_id       = azurerm_user_assigned_identity.foundry_project.principal_id
}

resource "azurerm_role_assignment" "project_cosmos_operator" {
  scope              = azurerm_cosmosdb_account.agent.id
  role_definition_id = local.cosmos_db_operator_role_id
  principal_id       = azurerm_user_assigned_identity.foundry_project.principal_id
}

resource "azurerm_cosmosdb_sql_role_assignment" "project_cosmos_data" {
  resource_group_name = azurerm_resource_group.baseline.name
  account_name        = azurerm_cosmosdb_account.agent.name
  role_definition_id  = local.cosmos_db_data_contributor_role_id
  principal_id        = azurerm_user_assigned_identity.foundry_project.principal_id
  scope               = azurerm_cosmosdb_account.agent.id

  depends_on = [
    azapi_resource.foundry_project_capability_host,
  ]
}

resource "azapi_resource" "foundry_cosmos_connection" {
  type      = "Microsoft.CognitiveServices/accounts/projects/connections@2026-05-15-preview"
  name      = local.project_cosmos_conn_name
  parent_id = azapi_resource.foundry_project.id

  schema_validation_enabled = false
  response_export_values    = ["*"]

  body = {
    properties = {
      authType      = "AAD"
      category      = "CosmosDB"
      target        = azurerm_cosmosdb_account.agent.endpoint
      isSharedToAll = false
      metadata = {
        ApiType    = "Azure"
        ResourceId = azurerm_cosmosdb_account.agent.id
        location   = azurerm_cosmosdb_account.agent.location
      }
    }
  }

  depends_on = [
    azurerm_role_assignment.project_cosmos_operator,
  ]
}

resource "azapi_resource" "foundry_storage_connection" {
  type      = "Microsoft.CognitiveServices/accounts/projects/connections@2026-05-15-preview"
  name      = local.project_storage_conn_name
  parent_id = azapi_resource.foundry_project.id

  schema_validation_enabled = false
  response_export_values    = ["*"]

  body = {
    properties = {
      authType      = "AAD"
      category      = "AzureStorageAccount"
      target        = azurerm_storage_account.agent.primary_blob_endpoint
      isSharedToAll = false
      metadata = {
        ApiType    = "Azure"
        ResourceId = azurerm_storage_account.agent.id
        location   = azurerm_storage_account.agent.location
      }
    }
  }

  depends_on = [
    azapi_resource.foundry_cosmos_connection,
    azurerm_role_assignment.project_storage_blob_owner,
  ]
}

resource "azapi_resource" "foundry_search_connection" {
  type      = "Microsoft.CognitiveServices/accounts/projects/connections@2026-05-15-preview"
  name      = local.project_search_conn_name
  parent_id = azapi_resource.foundry_project.id

  schema_validation_enabled = false
  response_export_values    = ["*"]

  body = {
    properties = {
      authType      = "AAD"
      category      = "CognitiveSearch"
      target        = azurerm_search_service.agent.query_keys[0] == null ? "https://${azurerm_search_service.agent.name}.search.windows.net" : "https://${azurerm_search_service.agent.name}.search.windows.net"
      isSharedToAll = false
      metadata = {
        ApiType    = "Azure"
        ResourceId = azurerm_search_service.agent.id
        location   = azurerm_search_service.agent.location
      }
    }
  }

  depends_on = [
    azapi_resource.foundry_storage_connection,
    azurerm_role_assignment.project_search_service_contributor,
    azurerm_role_assignment.project_search_index_contributor,
  ]
}

resource "azapi_resource" "foundry_project_capability_host" {
  type      = "Microsoft.CognitiveServices/accounts/projects/capabilityHosts@2026-05-15-preview"
  name      = local.project_capability_host
  parent_id = azapi_resource.foundry_project.id

  schema_validation_enabled = false
  response_export_values    = ["*"]

  body = {
    properties = {
      capabilityHostKind       = "Agents"
      storageConnections       = [azapi_resource.foundry_storage_connection.name]
      threadStorageConnections = [azapi_resource.foundry_cosmos_connection.name]
      vectorStoreConnections   = [azapi_resource.foundry_search_connection.name]
    }
  }

  depends_on = [
    azapi_resource.foundry_account_capability_host,
    azapi_resource.foundry_search_connection,
  ]
}

resource "azurerm_service_plan" "app" {
  name                   = local.app_service_plan_name
  resource_group_name    = azurerm_resource_group.baseline.name
  location               = azurerm_resource_group.baseline.location
  os_type                = "Linux"
  sku_name               = "P1v3"
  worker_count           = 3
  zone_balancing_enabled = true
  tags                   = var.tags
}

resource "azurerm_linux_web_app" "app" {
  name                          = local.app_name
  resource_group_name           = azurerm_resource_group.baseline.name
  location                      = azurerm_resource_group.baseline.location
  service_plan_id               = azurerm_service_plan.app.id
  virtual_network_subnet_id     = azurerm_subnet.app_service.id
  https_only                    = true
  public_network_access_enabled = false
  tags                          = var.tags

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.app_service.id]
  }

  app_settings = merge(
    {
      APPLICATIONINSIGHTS_CONNECTION_STRING = azurerm_application_insights.baseline.connection_string
      AIProjectEndpoint                     = local.foundry_project_endpoint
      AZURE_CLIENT_ID                       = azurerm_user_assigned_identity.app_service.client_id
      AIAgentId                             = "set-after-agent-deployment"
      AIAgentVersion                        = "set-after-agent-deployment"
      XDT_MicrosoftApplicationInsights_Mode = "Recommended"
    },
    var.publish_file_name != null ? {
      WEBSITE_RUN_FROM_PACKAGE                     = "${azurerm_storage_account.deployment.primary_blob_endpoint}${azurerm_storage_container.deployment.name}/${var.publish_file_name}"
      WEBSITE_RUN_FROM_PACKAGE_BLOB_MI_RESOURCE_ID = azurerm_user_assigned_identity.app_service.id
    } : {}
  )

  site_config {
    always_on              = true
    ftps_state             = "Disabled"
    minimum_tls_version    = "1.2"
    vnet_route_all_enabled = true

    application_stack {
      dotnet_version = "8.0"
    }
  }

  depends_on = [
    azurerm_role_assignment.app_service_deployment_storage,
    azurerm_role_assignment.app_service_foundry,
  ]
}

resource "azurerm_private_endpoint" "app_service" {
  name                = "pe-front-end-web-app"
  location            = azurerm_resource_group.baseline.location
  resource_group_name = azurerm_resource_group.baseline.name
  subnet_id           = azurerm_subnet.private_endpoints.id
  tags                = var.tags

  private_service_connection {
    name                           = "front-end-web-app"
    private_connection_resource_id = azurerm_linux_web_app.app.id
    subresource_names              = ["sites"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "front-end-web-app"
    private_dns_zone_ids = [azurerm_private_dns_zone.zones["app_service"].id]
  }
}

resource "azurerm_monitor_autoscale_setting" "app" {
  name                = "${azurerm_service_plan.app.name}-autoscale"
  resource_group_name = azurerm_resource_group.baseline.name
  location            = azurerm_resource_group.baseline.location
  target_resource_id  = azurerm_service_plan.app.id
  tags                = var.tags

  profile {
    name = "cpu-scale"

    capacity {
      default = 3
      minimum = 3
      maximum = 5
    }

    rule {
      metric_trigger {
        metric_name        = "CpuPercentage"
        metric_namespace   = "microsoft.web/serverfarms"
        metric_resource_id = azurerm_service_plan.app.id
        time_grain         = "PT1M"
        statistic          = "Average"
        time_window        = "PT10M"
        time_aggregation   = "Average"
        operator           = "GreaterThan"
        threshold          = 70
      }

      scale_action {
        direction = "Increase"
        type      = "ChangeCount"
        value     = "1"
        cooldown  = "PT5M"
      }
    }
  }
}

resource "azurerm_public_ip" "app_gateway" {
  name                = local.app_gateway_public_ip_name
  location            = azurerm_resource_group.baseline.location
  resource_group_name = azurerm_resource_group.baseline.name
  allocation_method   = "Static"
  sku                 = "Standard"
  domain_name_label   = "fe-${var.base_name}"
  tags                = var.tags
}

resource "azurerm_web_application_firewall_policy" "app_gateway" {
  name                = "waf-${var.base_name}"
  location            = azurerm_resource_group.baseline.location
  resource_group_name = azurerm_resource_group.baseline.name
  tags                = var.tags

  policy_settings {
    enabled                     = true
    mode                        = "Prevention"
    request_body_check          = true
    file_upload_limit_in_mb     = 10
    max_request_body_size_in_kb = 128
  }

  managed_rules {
    managed_rule_set {
      type    = "OWASP"
      version = "3.2"
    }
  }
}

resource "azurerm_application_gateway" "baseline" {
  name                = local.app_gateway_name
  location            = azurerm_resource_group.baseline.location
  resource_group_name = azurerm_resource_group.baseline.name
  firewall_policy_id  = azurerm_web_application_firewall_policy.app_gateway.id
  http2_enabled       = true
  zones               = ["1", "2", "3"]
  tags                = var.tags

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.app_gateway.id]
  }

  sku {
    name = "WAF_v2"
    tier = "WAF_v2"
  }

  ssl_policy {
    policy_type          = "Custom"
    min_protocol_version = "TLSv1_2"
    cipher_suites = [
      "TLS_ECDHE_RSA_WITH_AES_256_GCM_SHA384",
      "TLS_ECDHE_RSA_WITH_AES_128_GCM_SHA256",
    ]
  }

  gateway_ip_configuration {
    name      = "appGatewayIpConfig"
    subnet_id = azurerm_subnet.app_gateway.id
  }

  frontend_ip_configuration {
    name                 = "public-frontend"
    public_ip_address_id = azurerm_public_ip.app_gateway.id
  }

  frontend_port {
    name = local.app_gateway_tls_enabled ? "port-443" : "port-80"
    port = local.app_gateway_port
  }

  dynamic "ssl_certificate" {
    for_each = local.app_gateway_tls_enabled ? [1] : []
    content {
      name                = "gateway-cert"
      key_vault_secret_id = azurerm_key_vault_secret.gateway_certificate[0].versionless_id
    }
  }

  backend_address_pool {
    name  = "pool-${local.app_name}"
    fqdns = [azurerm_linux_web_app.app.default_hostname]
  }

  probe {
    name                                      = "probe-web"
    protocol                                  = "Https"
    path                                      = "/favicon.ico"
    interval                                  = 30
    timeout                                   = 30
    unhealthy_threshold                       = 3
    pick_host_name_from_backend_http_settings = true

    match {
      status_code = ["200-399", "401", "403"]
    }
  }

  backend_http_settings {
    name                                = "WebAppBackendHttps"
    cookie_based_affinity               = "Disabled"
    path                                = "/"
    port                                = 443
    protocol                            = "Https"
    request_timeout                     = 20
    pick_host_name_from_backend_address = true
    probe_name                          = "probe-web"
  }

  http_listener {
    name                           = "WebAppListener"
    frontend_ip_configuration_name = "public-frontend"
    frontend_port_name             = local.app_gateway_tls_enabled ? "port-443" : "port-80"
    protocol                       = local.app_gateway_protocol
    host_name                      = var.custom_domain_name == null ? null : "www.${var.custom_domain_name}"
    ssl_certificate_name           = local.app_gateway_tls_enabled ? "gateway-cert" : null
    require_sni                    = local.app_gateway_tls_enabled && var.custom_domain_name != null
  }

  request_routing_rule {
    name                       = "WebAppRoutingRule"
    priority                   = 100
    rule_type                  = "Basic"
    http_listener_name         = "WebAppListener"
    backend_address_pool_name  = "pool-${local.app_name}"
    backend_http_settings_name = "WebAppBackendHttps"
  }

  autoscale_configuration {
    min_capacity = 2
    max_capacity = 5
  }

  depends_on = [
    azurerm_role_assignment.app_gateway_kv,
    azurerm_private_endpoint.app_service,
  ]
}

resource "azurerm_management_lock" "agent_storage" {
  name       = "${azurerm_storage_account.agent.name}-lock"
  scope      = azurerm_storage_account.agent.id
  lock_level = "CanNotDelete"
  notes      = "Prevent accidental deletion of the Foundry Agent Service blob store."
}

resource "azurerm_management_lock" "agent_search" {
  name       = "${azurerm_search_service.agent.name}-lock"
  scope      = azurerm_search_service.agent.id
  lock_level = "CanNotDelete"
  notes      = "Prevent accidental deletion of the Foundry Agent Service vector store."
}

resource "azurerm_management_lock" "agent_cosmos" {
  name       = "${azurerm_cosmosdb_account.agent.name}-lock"
  scope      = azurerm_cosmosdb_account.agent.id
  lock_level = "CanNotDelete"
  notes      = "Prevent accidental deletion of the Foundry Agent Service conversation store."
}

resource "azurerm_role_assignment" "portal_user" {
  count = var.foundry_portal_user_object_id == null ? 0 : 1

  scope              = azapi_resource.foundry_account.id
  role_definition_id = local.foundry_user_role_definition_id
  principal_id       = var.foundry_portal_user_object_id
}

resource "azurerm_role_assignment" "debug_search_reader" {
  count = var.debug_user_object_id == null ? 0 : 1

  scope              = azurerm_search_service.agent.id
  role_definition_id = local.search_index_data_contributor_role_id
  principal_id       = var.debug_user_object_id
}

resource "azurerm_role_assignment" "debug_storage_reader" {
  count = var.debug_user_object_id == null ? 0 : 1

  scope              = azurerm_storage_account.agent.id
  role_definition_id = local.storage_blob_data_owner_role_id
  principal_id       = var.debug_user_object_id
}

resource "azurerm_role_assignment" "debug_cosmos_reader" {
  count = var.debug_user_object_id == null ? 0 : 1

  scope              = azurerm_cosmosdb_account.agent.id
  role_definition_id = local.cosmos_db_account_reader_role_id
  principal_id       = var.debug_user_object_id
}

resource "azurerm_monitor_diagnostic_setting" "web_app" {
  name                       = "default"
  target_resource_id         = azurerm_linux_web_app.app.id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.baseline.id

  enabled_log { category = "AppServiceHTTPLogs" }
  enabled_log { category = "AppServiceConsoleLogs" }
  enabled_log { category = "AppServiceAppLogs" }
  enabled_log { category = "AppServicePlatformLogs" }
}

resource "azurerm_monitor_diagnostic_setting" "app_gateway" {
  name                       = "default"
  target_resource_id         = azurerm_application_gateway.baseline.id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.baseline.id

  enabled_log { category = "ApplicationGatewayAccessLog" }
  enabled_log { category = "ApplicationGatewayPerformanceLog" }
  enabled_log { category = "ApplicationGatewayFirewallLog" }
}

resource "azurerm_monitor_diagnostic_setting" "firewall" {
  name                       = "default"
  target_resource_id         = azurerm_firewall.baseline.id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.baseline.id

  enabled_log { category = "AzureFirewallApplicationRule" }
  enabled_log { category = "AzureFirewallNetworkRule" }
}

resource "azurerm_monitor_diagnostic_setting" "key_vault" {
  name                       = "default"
  target_resource_id         = azurerm_key_vault.baseline.id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.baseline.id

  enabled_log { category = "AuditEvent" }
}

resource "azurerm_monitor_diagnostic_setting" "storage_agent" {
  name                       = "default"
  target_resource_id         = "${azurerm_storage_account.agent.id}/blobServices/default"
  log_analytics_workspace_id = azurerm_log_analytics_workspace.baseline.id

  enabled_log { category = "StorageRead" }
  enabled_log { category = "StorageWrite" }
  enabled_log { category = "StorageDelete" }
}

resource "azurerm_monitor_diagnostic_setting" "storage_deployment" {
  name                       = "default"
  target_resource_id         = "${azurerm_storage_account.deployment.id}/blobServices/default"
  log_analytics_workspace_id = azurerm_log_analytics_workspace.baseline.id

  enabled_log { category = "StorageRead" }
  enabled_log { category = "StorageWrite" }
  enabled_log { category = "StorageDelete" }
}

resource "azurerm_monitor_diagnostic_setting" "search" {
  name                       = "default"
  target_resource_id         = azurerm_search_service.agent.id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.baseline.id

  enabled_log { category = "OperationLogs" }
}

resource "azurerm_monitor_diagnostic_setting" "cosmos" {
  name                       = "default"
  target_resource_id         = azurerm_cosmosdb_account.agent.id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.baseline.id

  enabled_log { category = "DataPlaneRequests" }
  enabled_log { category = "PartitionKeyRUConsumption" }
  enabled_log { category = "ControlPlaneRequests" }
}

resource "azurerm_monitor_diagnostic_setting" "foundry" {
  name                       = "default"
  target_resource_id         = azapi_resource.foundry_account.id
  log_analytics_workspace_id = azurerm_log_analytics_workspace.baseline.id

  enabled_log { category = "Audit" }
  enabled_log { category = "RequestResponse" }
  enabled_log { category = "AzureOpenAIRequestUsage" }
  enabled_log { category = "Trace" }
}
