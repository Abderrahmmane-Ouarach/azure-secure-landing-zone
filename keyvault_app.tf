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
  value        = var.key_vault_secret_demo
  key_vault_id = azurerm_key_vault.lz.id
  depends_on   = [azurerm_role_assignment.me_secrets_officer]
}


