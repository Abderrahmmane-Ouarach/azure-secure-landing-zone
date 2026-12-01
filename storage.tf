resource "random_string" "suffix" {
  length  = 6
  upper   = false
  special = false
}

resource "azurerm_storage_account" "lz" {
  name                     = "stlz${random_string.suffix.result}"
  resource_group_name      = azurerm_resource_group.lz.name
  location                 = azurerm_resource_group.lz.location
  account_tier             = "Standard"
  account_replication_type = "LRS"

  # to match policies
  allow_nested_items_to_be_public = false
  https_traffic_only_enabled      = true
  min_tls_version                 = "TLS1_2"

  tags = {
    environment = "dev"
  }

  # to create first policies to follow its rules
  depends_on = [
    azurerm_resource_group_policy_assignment.no_public_blob,
    azurerm_resource_group_policy_assignment.secure_transfer,
    azurerm_resource_group_policy_assignment.allowed_locations,
    azurerm_resource_group_policy_assignment.require_tag,
  ]
}