locals {
  resource_group = {
    name     = var.create_resource_group ? azurerm_resource_group.main[0].name : var.resource_group_name
    location = var.location
  }
}

locals {
  appgw_cidr = !var.use_brown_field_application_gateway && !var.bring_your_own_vnet ? "10.225.0.0/16" : "10.52.1.0/24"
}

# Locals block for hardcoded names
locals {
  backend_address_pool_name      = try("${azurerm_virtual_network.test[0].name}-beap", "")
  frontend_ip_configuration_name = try("${azurerm_virtual_network.test[0].name}-feip", "")
  frontend_port_name             = try("${azurerm_virtual_network.test[0].name}-feport", "")
  http_setting_name              = try("${azurerm_virtual_network.test[0].name}-be-htst", "")
  listener_name                  = try("${azurerm_virtual_network.test[0].name}-httplstn", "")
  request_routing_rule_name      = try("${azurerm_virtual_network.test[0].name}-rqrt", "")
}

resource "azurerm_public_ip" "pip" {
  count = var.use_brown_field_application_gateway && var.bring_your_own_vnet ? 1 : 0

  allocation_method   = "Static"
  location            = local.resource_group.location
  name                = "appgw-pip"
  resource_group_name = local.resource_group.name
  sku                 = "Standard"
}

resource "random_id" "prefix" {
  byte_length = 8
}

resource "random_id" "name" {
  byte_length = 8
}

resource "random_string" "acr_suffix" {
  length  = 8
  numeric = true
  special = false
  upper   = false
}

resource "azurerm_resource_group" "main" {
  count = var.create_resource_group ? 1 : 0

  location = var.location
  name     = coalesce(var.resource_group_name, "${random_id.prefix.hex}-rg")
}

resource "azurerm_virtual_network" "test" {
  count = var.bring_your_own_vnet ? 1 : 0

  address_space       = ["10.52.0.0/16"]
  location            = local.resource_group.location
  name                = "${random_id.prefix.hex}-vn"
  resource_group_name = local.resource_group.name
}

resource "azurerm_subnet" "test" {
  count = var.bring_your_own_vnet ? 1 : 0

  address_prefixes     = ["10.52.0.0/24"]
  name                 = "${random_id.prefix.hex}-sn"
  resource_group_name  = local.resource_group.name
  virtual_network_name = azurerm_virtual_network.test[0].name
}

resource "azurerm_subnet" "appgw" {
  count = var.use_brown_field_application_gateway && var.bring_your_own_vnet ? 1 : 0

  address_prefixes     = [local.appgw_cidr]
  name                 = "${random_id.prefix.hex}-gw"
  resource_group_name  = local.resource_group.name
  virtual_network_name = azurerm_virtual_network.test[0].name
}

resource "azurerm_application_gateway" "appgw" {
  count = var.use_brown_field_application_gateway && var.bring_your_own_vnet ? 1 : 0

  location = local.resource_group.location
  #checkov:skip=CKV_AZURE_120:We don't need the WAF for this simple example
  name                = "ingress"
  resource_group_name = local.resource_group.name

  backend_address_pool {
    name = local.backend_address_pool_name
  }
  backend_http_settings {
    cookie_based_affinity = "Disabled"
    name                  = local.http_setting_name
    port                  = 80
    protocol              = "Http"
    request_timeout       = 1
  }
  frontend_ip_configuration {
    name                 = local.frontend_ip_configuration_name
    public_ip_address_id = azurerm_public_ip.pip[0].id
  }
  frontend_port {
    name = local.frontend_port_name
    port = 80
  }
  gateway_ip_configuration {
    name      = "appGatewayIpConfig"
    subnet_id = azurerm_subnet.appgw[0].id
  }
  http_listener {
    frontend_ip_configuration_name = local.frontend_ip_configuration_name
    frontend_port_name             = local.frontend_port_name
    name                           = local.listener_name
    protocol                       = "Http"
  }
  request_routing_rule {
    http_listener_name         = local.listener_name
    name                       = local.request_routing_rule_name
    rule_type                  = "Basic"
    backend_address_pool_name  = local.backend_address_pool_name
    backend_http_settings_name = local.http_setting_name
    priority                   = 1
  }
  sku {
    name     = "Standard_v2"
    tier     = "Standard_v2"
    capacity = 1
  }

  lifecycle {
    ignore_changes = [
      tags,
      backend_address_pool,
      backend_http_settings,
      http_listener,
      probe,
      request_routing_rule,
      url_path_map,
      zones,
    ]
  }
}

module "aks" {
  prefix  = random_id.name.hex
  source  = "Azure/aks/azurerm"
  version = "11.0.0"
  # insert the 2 required variables here
  location            = local.resource_group.location
  resource_group_name = local.resource_group.name
  network_plugin                                  = "azure"
  network_policy                                  = "azure"
  attached_acr_id_map = {
    example = azurerm_container_registry.example.id
  }
  green_field_application_gateway_for_ingress = var.use_brown_field_application_gateway ? null : {
    name        = "ingress"
    subnet_cidr = local.appgw_cidr
  }
  brown_field_application_gateway_for_ingress = var.use_brown_field_application_gateway ? {
    id        = azurerm_application_gateway.appgw[0].id
    subnet_id = azurerm_subnet.appgw[0].id
  } : null
  create_role_assignments_for_application_gateway = var.create_role_assignments_for_application_gateway
  vnet_subnet = var.bring_your_own_vnet ? {
        id = azurerm_subnet.test[0].id
    } : null
  role_based_access_control_enabled               = true
  rbac_aad_azure_rbac_enabled = true
  rbac_aad_tenant_id                              = data.azurerm_client_config.this.tenant_id
  depends_on = [
        azurerm_subnet.test,
    ]
}

resource "azurerm_container_registry" "example" {
  location            = local.resource_group.location
  name                = "aksacrtest${random_string.acr_suffix.result}"
  resource_group_name = local.resource_group.name
  sku                 = "Premium"
}