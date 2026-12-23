# A made-up shop on Azure, for testing the CostLens code check against Azure policies. Nothing here is deployed.
# Some resources break common cost policies on purpose: a premium disk nobody attaches, storage with old TLS and no
# lifecycle rule, an App Service plan whose app is turned off, a public address on nothing, and no owner tag.

terraform {
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
}

provider "azurerm" {
  features {}
}

variable "location" {
  default = "centralindia"
}

resource "azurerm_resource_group" "shop" {
  name     = "shop"
  location = var.location
  tags = {
    owner       = "shop-team@example.com"
    environment = "dev"
  }
}

resource "azurerm_storage_account" "images" {
  name                     = "shopimages"
  resource_group_name      = azurerm_resource_group.shop.name
  location                 = var.location
  account_tier             = "Standard"
  account_replication_type = "GRS"
  min_tls_version          = "TLS1_0"
  tags = {
    environment = "dev"
  }
}

resource "azurerm_service_plan" "web" {
  name                = "shop-web"
  resource_group_name = azurerm_resource_group.shop.name
  location            = var.location
  os_type             = "Linux"
  sku_name            = "P1v3"
  worker_count        = 2
}

resource "azurerm_linux_web_app" "storefront" {
  name                = "shop-storefront"
  resource_group_name = azurerm_resource_group.shop.name
  location            = var.location
  service_plan_id     = azurerm_service_plan.web.id
  enabled             = false
  https_only          = true
  site_config {}
  tags = {
    owner = "shop-team@example.com"
  }
}

resource "azurerm_linux_virtual_machine" "worker" {
  name                  = "shop-worker"
  resource_group_name   = azurerm_resource_group.shop.name
  location              = var.location
  size                  = "Standard_D4s_v5"
  admin_username        = "azureuser"
  network_interface_ids = []
  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "Premium_LRS"
  }
  source_image_reference {
    publisher = "Canonical"
    offer     = "ubuntu-24_04-lts"
    sku       = "server"
    version   = "latest"
  }
  tags = {
    owner       = "shop-team@example.com"
    environment = "dev"
  }
}

resource "azurerm_managed_disk" "spare" {
  name                 = "shop-spare"
  resource_group_name  = azurerm_resource_group.shop.name
  location             = var.location
  storage_account_type = "Premium_LRS"
  create_option        = "Empty"
  disk_size_gb         = 256
}

resource "azurerm_public_ip" "unused" {
  name                = "shop-unused-ip"
  resource_group_name = azurerm_resource_group.shop.name
  location            = var.location
  allocation_method   = "Static"
  sku                 = "Standard"
}

resource "azurerm_container_registry" "images" {
  name                = "shopregistry"
  resource_group_name = azurerm_resource_group.shop.name
  location            = var.location
  sku                 = "Premium"
}
