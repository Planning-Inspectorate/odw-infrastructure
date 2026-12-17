# common variables loaded by default
# see https://developer.hashicorp.com/terraform/language/values/variables#variable-definitions-tfvars-files

data_lake_storage_containers = [
  "backup-logs",
  "odw-curated",
  "odw-raw",
  "odw-standardised",
  "odw-harmonised",
  "odw-config",
  "odw-meta-db"
]

service_bus_topics_and_subscriptions = [
  {
    name          = "pins-inspector"
    subscriptions = {}
  },
  {
    name = "applications-application-update"
    subscriptions = {
      "applications-application-update-odw-sub"      = {},
      "applications-application-update-odw-wake-sub" = {}
    }
  },
  {
    name = "applications-notify-email"
    subscriptions = {
      "applications-notify-email-odw-sub"      = {},
      "applications-notify-email-odw-wake-sub" = {}
    }
  },
  {
    name = "applications-representation"
    subscriptions = {
      "applications-representation-odw-sub"      = {},
      "applications-representation-odw-wake-sub" = {}
    }
  },
  {
    name = "applications-crowndev-application"
    subscriptions = {
      "applications-crowndev-application-odw-sub"      = {},
      "applications-crowndev-application-odw-wake-sub" = {}
    }
  },
  {
    name = "applications-s62a-application"
    subscriptions = {
      "applications-s62a-application-odw-sub" = {},
      "applications-s62a-application-odw-wake-sub" = {}
    }
  },
  {
    name = "plans-case" # For Local Plans
    subscriptions = {
      "plans-case-odw-sub"      = {},
      "plans-case-odw-wake-sub" = {}
    }
  },
  {
    name = "plans-event" # For Local Plans
    subscriptions = {
      "plans-event-odw-sub"      = {},
      "plans-event-odw-wake-sub" = {}
    }
  },
]

tooling_config = {
  network_name    = "pins-vnet-shared-tooling-uks"
  network_rg      = "pins-rg-shared-tooling-uks"
  subscription_id = "edb1ff78-90da-4901-a497-7e79f966f8e2"
}

vnet_subnets = [
  {
    "name" : "AzureBastionSubnet",
    "new_bits" : 4 # /28
    service_endpoints  = []
    service_delegation = []
  },
  {
    "name" : "FunctionAppSubnet",
    "new_bits" : 4 # /28
    service_endpoints = ["Microsoft.KeyVault", "Microsoft.ServiceBus", "Microsoft.Storage"]
    service_delegation = [
      {
        delegation_name = "Microsoft.Web/serverFarms"
        actions         = ["Microsoft.Network/virtualNetworks/subnets/action"]
      }
    ]
  },
  {
    # SAP BTP proxy VMSS + PLS NAT subnet (THEODW-3385).
    # PLS network policies must be disabled on this subnet.
    # Positioned here (after the other /28s and before the /26s) so it
    # slots into the /27 gap left by /26 alignment; keeps all existing
    # subnet CIDRs unchanged.
    "name" : "SapPlsSubnet",
    "new_bits" : 4 # /28 - 11 usable IPs, enough for 2-VMSS + LB + NAT
    service_endpoints                             = []
    service_delegation                            = []
    private_link_service_network_policies_enabled = false
  },
  {
    "name" : "SynapseEndpointSubnet",
    "new_bits" : 2 # /26
    service_endpoints  = []
    service_delegation = []
  },
  {
    "name" : "ComputeSubnet"
    "new_bits" : 2 # /26
    service_endpoints  = ["Microsoft.KeyVault", "Microsoft.Storage"]
    service_delegation = []
  },
  {
    "name" : "ApimSubnet",
    "new_bits" : 2 # /26
    service_endpoints  = []
    service_delegation = []
  },
]
