resource "azurerm_resource_group" "function_app" {
  count = var.function_app_enabled ? 1 : 0

  name     = "pins-rg-function-app-${local.resource_suffix}"
  location = module.azure_region.location_cli

  tags = local.tags
}

resource "azurerm_resource_group" "function_app_failover" {
  count = var.function_app_enabled && var.failover_deployment ? 1 : 0

  name     = "pins-rg-function-app-${local.resource_suffix_failover}"
  location = module.azure_region.paired_location.location_cli

  tags = local.tags
}

module "service_plan" {
  count = var.function_app_enabled ? 1 : 0

  source = "./modules/service-plan"

  resource_group_name = azurerm_resource_group.function_app[0].name
  service_name        = local.service_name
  environment         = var.environment
  location            = module.azure_region.location_cli
  tags                = local.tags
}

module "service_plan_failover" {
  count = var.function_app_enabled && var.failover_deployment ? 1 : 0

  source = "./modules/service-plan"

  resource_group_name = azurerm_resource_group.function_app_failover[0].name
  service_name        = local.service_name
  environment         = var.environment
  location            = module.azure_region.paired_location.location_cli
  tags                = local.tags
}

module "storage_account" {
  for_each = {
    for function_app in local.function_app : function_app.name => function_app if var.function_app_enabled == true
  }

  source = "./modules/storage-account"

  resource_group_name                     = azurerm_resource_group.function_app[0].name
  service_name                            = local.service_name
  environment                             = var.environment
  location                                = module.azure_region.location_cli
  network_rules_enabled                   = true
  network_rule_virtual_network_subnet_ids = concat([module.synapse_network.vnet_subnets[local.functionapp_subnet_name], module.synapse_network.vnet_subnets[local.compute_subnet_name]])
  defender_private_link_access            = local.defender_private_link_access
  shares = [
    {
      name  = "pins-${each.key}-${local.resource_suffix}"
      quota = 5120
    }
  ]

  tags = merge(
    local.tags,
    var.environment == "prod" ? {
      PersonalData = "Yes"
    } : {}
  )
}


module "storage_account_failover" {
  for_each = {
    for function_app in local.function_app : function_app.name => function_app if var.function_app_enabled && var.failover_deployment == true
  }

  source = "./modules/storage-account"

  resource_group_name                     = azurerm_resource_group.function_app_failover[0].name
  service_name                            = local.service_name
  environment                             = var.environment
  location                                = module.azure_region.paired_location.location_cli
  tags                                    = local.tags
  network_rules_enabled                   = true
  network_rule_virtual_network_subnet_ids = concat([module.synapse_network_failover.vnet_subnets[local.functionapp_subnet_name], module.synapse_network_failover.vnet_subnets[local.compute_subnet_name]])
  defender_private_link_access            = local.defender_private_link_access
  shares = [
    {
      name  = "pins-${each.key}-${local.resource_suffix_failover}"
      quota = 5120
    }
  ]
}

# Commenting out because the current configuration is broken, and we may need
# something like this if the PoC goes ahead.
# module "storage_account_openlineage" {
#   count = var.openlineage_function_app.enabled ? 1 : 0
#
#   source = "./modules/storage-account"
#
#   resource_group_name                     = azurerm_resource_group.function_app[0].name
#   service_name                            = local.service_name
#   environment                             = var.environment
#   location                                = module.azure_region.location_cli
#   tags                                    = local.tags
#   network_rules_enabled                   = true
#   network_rule_virtual_network_subnet_ids = concat([module.synapse_network.vnet_subnets[local.functionapp_subnet_name], module.synapse_network.vnet_subnets[local.compute_subnet_name]])
#   container_name                          = var.openlineage_storage_account.container_name
#   tables                                  = var.openlineage_storage_account.tables
#   shares = [
#     {
#       name  = var.openlineage_function_app.function_app_receiver
#       quota = 5120
#     },
#     {
#       name  = var.openlineage_function_app.function_app_parser
#       quota = 5120
#     }
#   ]
# }

module "function_app" {
  for_each = {
    for function_app in local.function_app : function_app.name => function_app if var.function_app_enabled == true
  }

  source = "./modules/function-app"

  resource_group_name           = azurerm_resource_group.function_app[0].name
  function_app_name             = each.key
  public_network_access_enabled = var.function_app_public_network_access_enabled
  service_name                  = local.service_name
  service_plan_id               = module.service_plan[0].id
  storage_account_name          = module.storage_account[each.key].storage_name
  storage_account_access_key    = module.storage_account[each.key].primary_access_key
  environment                   = var.environment
  location                      = module.azure_region.location_cli
  application_insights_key      = azurerm_application_insights.function_app_insights[each.key].instrumentation_key
  synapse_vnet_subnet_names     = module.synapse_network.vnet_subnets
  app_settings                  = try(each.value.app_settings, null)
  connection_strings            = each.value.connection_strings
  site_config                   = each.value.site_config
  file_share_name               = "pins-${each.key}-${local.resource_suffix}"
  servicebus_namespace          = local.odt_nsips_back_office.service_bus_name
  servicebus_namespace_appeals  = local.odt_appeals_back_office.service_bus_name
  servicebus_namespace_odw      = module.synapse_ingestion.service_bus_namespace_name
  message_storage_account       = local.message_storage_account
  message_storage_container     = var.message_storage_container

  tags = merge(
    local.tags,
    var.environment == "prod" ? {
      CriticalityRating = "Level 1"
      PersonalData      = "Yes"
    } : {}
  )
}

resource "azurerm_private_endpoint" "function_app" {
  for_each = {
    for app_name, app in module.function_app : app_name => app
    if var.function_app_private_endpoint_enabled && var.function_app_enabled
  }

  name                = "pins-pe-fnapp-${each.key}-${local.resource_suffix}"
  resource_group_name = azurerm_resource_group.network.name
  location            = module.azure_region.location_cli
  subnet_id           = module.synapse_network.vnet_subnets["SynapseEndpointSubnet"]

  private_dns_zone_group {
    name                 = "functionAppPrivateDnsZone"
    private_dns_zone_ids = [data.azurerm_private_dns_zone.tooling_azurewebsites[0].id]
  }

  private_service_connection {
    name                           = "pins-psc-fnapp-${each.key}-${local.resource_suffix}"
    is_manual_connection           = false
    private_connection_resource_id = each.value.id
    subresource_names              = ["sites"]
  }

  tags = local.tags
}

resource "azurerm_private_endpoint" "function_app_failover" {
  for_each = {
    for app_name, app in module.function_app_failover : app_name => app
    if var.function_app_private_endpoint_enabled && var.function_app_enabled && var.failover_deployment
  }

  name                = "pins-pe-fnapp-${each.key}-${local.resource_suffix_failover}"
  resource_group_name = azurerm_resource_group.network_failover.name
  location            = module.azure_region.paired_location.location_cli
  subnet_id           = module.synapse_network_failover.vnet_subnets["SynapseEndpointSubnet"]

  private_dns_zone_group {
    name                 = "functionAppPrivateDnsZone"
    private_dns_zone_ids = [data.azurerm_private_dns_zone.tooling_azurewebsites[0].id]
  }

  private_service_connection {
    name                           = "pins-psc-fnapp-${each.key}-${local.resource_suffix_failover}"
    is_manual_connection           = false
    private_connection_resource_id = each.value.id
    subresource_names              = ["sites"]
  }

  tags = local.tags
}

module "function_app_failover" {
  for_each = {
    for function_app in local.function_app : function_app.name => function_app if var.function_app_enabled && var.failover_deployment == true
  }

  source = "./modules/function-app"

  resource_group_name           = azurerm_resource_group.function_app_failover[0].name
  function_app_name             = each.key
  public_network_access_enabled = var.function_app_public_network_access_enabled
  service_name                  = local.service_name
  service_plan_id               = module.service_plan_failover[0].id
  storage_account_name          = module.storage_account_failover[each.key].storage_name
  storage_account_access_key    = module.storage_account_failover[each.key].primary_access_key
  environment                   = var.environment
  location                      = module.azure_region.paired_location.location_cli
  tags                          = local.tags
  application_insights_key      = azurerm_application_insights.function_app_insights[each.key].instrumentation_key
  synapse_vnet_subnet_names     = module.synapse_network_failover.vnet_subnets
  app_settings                  = try(each.value.app_settings, null)
  site_config                   = each.value.site_config
  file_share_name               = "pins-${each.key}-${local.resource_suffix_failover}"
  servicebus_namespace          = local.odt_nsips_back_office.service_bus_name
  servicebus_namespace_odw      = var.service_bus_failover_enabled ? module.synapse_ingestion_failover[0].service_bus_namespace_name : module.synapse_ingestion.service_bus_namespace_name
}

# module "function_app_openlineage_receiver" {
#   count = var.openlineage_function_app.enabled ? 1 : 0
#
#   source = "./modules/function-app"
#
#   resource_group_name          = azurerm_resource_group.function_app[0].name
#   function_app_name            = var.openlineage_function_app.function_app_receiver
#   service_name                 = local.service_name
#   service_plan_id              = module.service_plan[0].id
#   environment                  = var.environment
#   location                     = module.azure_region.location_cli
#   tags                         = local.tags
#   synapse_vnet_subnet_names    = module.synapse_network.vnet_subnets
#   app_settings                 = null
#   site_config                  = var.openlineage_function_app.site_config
#   application_insights_key     = azurerm_application_insights.function_app_insights["fnapp01"].instrumentation_key
#   file_share_name              = "pins-${var.openlineage_function_app.function_app_receiver}-${local.resource_suffix}"
#   servicebus_namespace         = var.odt_back_office_service_bus_name
#   servicebus_namespace_appeals = var.odt_appeals_back_office.service_bus_name
#   message_storage_account      = var.message_storage_account
#   message_storage_container    = var.message_storage_container
#   storage_account_name         = module.storage_account_openlineage[0].storage_name
#   storage_account_access_key   = module.storage_account_openlineage[0].primary_access_key
# }
#
# module "function_app_openlineage_parser" {
#   count = var.openlineage_function_app.enabled ? 1 : 0
#
#   source = "./modules/function-app"
#
#   resource_group_name          = azurerm_resource_group.function_app[0].name
#   function_app_name            = var.openlineage_function_app.function_app_parser
#   service_name                 = local.service_name
#   service_plan_id              = module.service_plan[0].id
#   environment                  = var.environment
#   location                     = module.azure_region.location_cli
#   tags                         = local.tags
#   synapse_vnet_subnet_names    = module.synapse_network.vnet_subnets
#   app_settings                 = null
#   site_config                  = var.openlineage_function_app.site_config
#   application_insights_key     = azurerm_application_insights.function_app_insights["fnapp01"].instrumentation_key
#   file_share_name              = "pins-${var.openlineage_function_app.function_app_parser}-${local.resource_suffix}"
#   servicebus_namespace         = var.odt_back_office_service_bus_name
#   servicebus_namespace_appeals = var.odt_appeals_back_office.service_bus_name
#   message_storage_account      = var.message_storage_account
#   message_storage_container    = var.message_storage_container
#   storage_account_name         = module.storage_account_openlineage[0].storage_name
#   storage_account_access_key   = module.storage_account_openlineage[0].primary_access_key
# }

resource "azurerm_role_assignment" "odt_servicebus_namespace" {
  for_each = {
    for function_app in local.function_app : function_app.name => function_app if var.function_app_enabled == true && var.external_resource_links_enabled
  }

  scope                = local.odt_nsips_back_office_service_bus_id
  role_definition_name = "Azure Service Bus Data receiver"
  principal_id         = module.function_app[each.key].identity[0].principal_id
}

resource "azurerm_role_assignment" "odt_appeals_servicebus_namespace" {
  for_each = {
    for function_app in local.function_app : function_app.name => function_app if var.function_app_enabled == true && local.odt_appeals_back_office.service_bus_enabled && var.external_resource_links_enabled
  }

  scope                = local.odt_appeals_back_office_service_bus_id
  role_definition_name = "Azure Service Bus Data receiver"
  principal_id         = module.function_app[each.key].identity[0].principal_id
}

resource "azurerm_role_assignment" "odw_servicebus_namespace" {
  for_each = {
    for function_app in local.function_app : function_app.name => function_app if var.function_app_enabled == true
  }

  scope                = module.synapse_ingestion.service_bus_namespace_id
  role_definition_name = "Azure Service Bus Data receiver"
  principal_id         = module.function_app[each.key].identity[0].principal_id
}

resource "azurerm_application_insights" "function_app_insights" {
  for_each = {
    for function_app in local.function_app : function_app.name => function_app if var.function_app_enabled == true
  }

  name                = "pins-${each.key}-${local.resource_suffix}-app-insights"
  location            = module.azure_region.location_cli
  resource_group_name = azurerm_resource_group.monitoring.name
  application_type    = "web"
  retention_in_days   = 30
  workspace_id        = module.synapse_monitoring.log_analytics_workspace_id

  tags = local.tags
}
