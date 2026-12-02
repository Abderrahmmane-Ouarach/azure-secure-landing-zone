data "azurerm_client_config" "current" {}

# --- Key Vault (autorisation par RBAC, pas de access policies) ---
resource "azurerm_key_vault" "lz" {
  # checkov:skip=CKV_AZURE_109: pas de regles pare-feu dans le MVP, acces controle par RBAC et jeton Entra ID
  # checkov:skip=CKV_AZURE_189: acces public conserve pour gerer le coffre depuis un poste, private endpoint en roadmap
  # checkov:skip=CKV2_AZURE_32: private endpoint hors perimetre du MVP (DNS prive et integration VNet necessaires)
  name                       = "kv-lz-${random_string.suffix.result}"
  resource_group_name        = azurerm_resource_group.lz.name
  location                   = azurerm_resource_group.lz.location
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  rbac_authorization_enabled = true
  soft_delete_retention_days = 7
  purge_protection_enabled   = true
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
  content_type    = "text/plain"
  expiration_date = "2027-12-31T00:00:00Z"
  key_vault_id = azurerm_key_vault.lz.id
  depends_on   = [azurerm_role_assignment.me_secrets_officer]
}


