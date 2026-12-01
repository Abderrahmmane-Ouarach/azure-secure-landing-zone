data "azurerm_client_config" "current" {}

# --- Key Vault (autorisation par RBAC, pas de access policies) ---
resource "azurerm_key_vault" "lz" {
  name                       = "kv-lz-${random_string.suffix.result}"
  resource_group_name        = azurerm_resource_group.lz.name
  location                   = azurerm_resource_group.lz.location
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  rbac_authorization_enabled = true
  soft_delete_retention_days = 7
  purge_protection_enabled   = false
  tags                       = { environment = "dev" }
}

# Toi : droit d'écrire des secrets (pour que Terraform crée le secret de démo)
resource "azurerm_role_assignment" "me_secrets_officer" {
  scope                = azurerm_key_vault.lz.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = data.azurerm_client_config.current.object_id
}

resource "azurerm_key_vault_secret" "demo" {
  name         = "demo-db-password"
  value        = "valeur-de-demo-pas-un-vrai-secret"
  key_vault_id = azurerm_key_vault.lz.id
  depends_on   = [azurerm_role_assignment.me_secrets_officer]
}

# --- App Service avec identité managée ---
resource "azurerm_service_plan" "lz" {
  name                = "asp-secure-lz"
  resource_group_name = azurerm_resource_group.lz.name
  location            = azurerm_resource_group.lz.location
  os_type             = "Linux"
  sku_name            = "F1"
  tags                = { environment = "dev" }
}

resource "azurerm_linux_web_app" "lz" {
  name                = "app-lz-${random_string.suffix.result}"
  resource_group_name = azurerm_resource_group.lz.name
  location            = azurerm_resource_group.lz.location
  service_plan_id     = azurerm_service_plan.lz.id
  https_only          = true
  tags                = { environment = "dev" }

  identity {
    type = "SystemAssigned"
  }

  site_config {
    always_on           = false
    minimum_tls_version = "1.2"
    ftps_state          = "Disabled"
    application_stack {
      node_version = "20-lts"
    }
  }

  app_settings = {
    DB_PASSWORD = "@Microsoft.KeyVault(SecretUri=${azurerm_key_vault_secret.demo.versionless_id})"
  }
}

# L'identité de l'application : lecture seule des secrets
resource "azurerm_role_assignment" "app_secrets_user" {
  scope                = azurerm_key_vault.lz.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_linux_web_app.lz.identity[0].principal_id
}