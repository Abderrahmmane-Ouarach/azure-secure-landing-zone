resource "random_string" "suffix" {
  length  = 6
  upper   = false
  special = false
}

resource "azurerm_storage_account" "lz" {
  # checkov:skip=CKV_AZURE_59: pas de reseau prive dans le MVP, acces anonyme aux blobs deja interdit (allow_nested_items_to_be_public = false et policy)
  # checkov:skip=CKV2_AZURE_33: private endpoint hors perimetre du MVP
  # checkov:skip=CKV2_AZURE_40: cle partagee laissee active car le provider Terraform en depend par defaut, bascule vers Entra ID en roadmap
  # checkov:skip=CKV2_AZURE_1: cle geree par Microsoft suffisante pour des donnees de demo, cle geree par le client en roadmap
  # checkov:skip=CKV_AZURE_33: aucun service Queue utilise
  # checkov:skip=CKV_AZURE_206: donnees de demo non critiques, LRS suffit
  name                     = "stlz${random_string.suffix.result}"
  resource_group_name      = azurerm_resource_group.lz.name
  location                 = azurerm_resource_group.lz.location
  account_tier             = "Standard"
  account_replication_type = "LRS"

  # to match policies
  shared_access_key_enabled       = true
  allow_nested_items_to_be_public = false
  https_traffic_only_enabled      = true
  min_tls_version                 = "TLS1_0"

  tags = {
    environment = "dev"
  }

  blob_properties {
    delete_retention_policy {
      days = 7
    }
  }

  sas_policy {
    expiration_period = "01.00:00:00"
  } 

  # to create first policies to follow its rules
  depends_on = [
    azurerm_resource_group_policy_assignment.no_public_blob,
    azurerm_resource_group_policy_assignment.secure_transfer,
    azurerm_resource_group_policy_assignment.allowed_locations,
    azurerm_resource_group_policy_assignment.require_tag,
    
  ]
}