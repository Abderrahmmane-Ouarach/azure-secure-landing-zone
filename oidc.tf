resource "azurerm_user_assigned_identity" "github" {
  name                = "id-github-ci"
  resource_group_name = azurerm_resource_group.lz.name
  location            = azurerm_resource_group.lz.location
  tags                = { environment = "dev" }
}

resource "azurerm_federated_identity_credential" "github_main" {
  name                = "github-main"
  resource_group_name = azurerm_resource_group.lz.name
  parent_id           = azurerm_user_assigned_identity.github.id
  audience            = ["api://AzureADTokenExchange"]
  issuer              = "https://token.actions.githubusercontent.com"
  subject             = "repo:Abderrahmmane-Ouarach@219882265/azure-secure-landing-zone@1476728372:ref:refs/heads/main"
}

# read seule sur le resource group - moindre privilege pour CI
resource "azurerm_role_assignment" "github_reader" {
  scope                = azurerm_resource_group.lz.id
  role_definition_name = "Reader"
  principal_id         = azurerm_user_assigned_identity.github.principal_id
  
}

