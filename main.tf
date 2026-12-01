resource "azurerm_resource_group" "lz" {
  name     = "rg-secure-lz"
  location = var.location
}

data "azurerm_policy_definition" "no_public_blob" {
  display_name = "Storage account public access should be disallowed"
}

resource "azurerm_resource_group_policy_assignment" "no_public_blob" {
  name                 = "deny-public-blob"
  resource_group_id    = azurerm_resource_group.lz.id
  policy_definition_id = data.azurerm_policy_definition.no_public_blob.id
  parameters = jsonencode({
    effect = { value = "Deny" }
  })
}


# --- Policy 2 : HTTPS obligatoire sur les storages ---
data "azurerm_policy_definition" "secure_transfer" {
  display_name = "Secure transfer to storage accounts should be enabled"
}

resource "azurerm_resource_group_policy_assignment" "secure_transfer" {
  name                 = "deny-http-storage"
  resource_group_id    = azurerm_resource_group.lz.id
  policy_definition_id = data.azurerm_policy_definition.secure_transfer.id
  parameters = jsonencode({
    effect = { value = "Deny" }
  })
}

# --- Policy 3 : régions autorisées uniquement ---
data "azurerm_policy_definition" "allowed_locations" {
  display_name = "Allowed locations"
}

resource "azurerm_resource_group_policy_assignment" "allowed_locations" {
  name                 = "allowed-locations"
  resource_group_id    = azurerm_resource_group.lz.id
  policy_definition_id = data.azurerm_policy_definition.allowed_locations.id
  parameters = jsonencode({
    listOfAllowedLocations = { value = [var.location, "germanywestcentral"] }
  })
}

# --- Policy 4 : tag "environment" obligatoire ---
data "azurerm_policy_definition" "require_tag" {
  display_name = "Require a tag on resources"
}

resource "azurerm_resource_group_policy_assignment" "require_tag" {
  name                 = "require-env-tag"
  resource_group_id    = azurerm_resource_group.lz.id
  policy_definition_id = data.azurerm_policy_definition.require_tag.id
  parameters = jsonencode({
    tagName = { value = "environment" }
  })
}