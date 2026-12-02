resource "azurerm_user_assigned_identity" "app" {
  name                = "id-app-lz"
  resource_group_name = azurerm_resource_group.lz.name
  location            = azurerm_resource_group.lz.location
  tags                = { environment = "dev" }
}

# L'identité de l'application : lecture seule des secrets
resource "azurerm_role_assignment" "app_secrets_user" {
  scope                = azurerm_key_vault.lz.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.app.principal_id
}

resource "azurerm_container_app_environment" "lz" {
  name                = "cae-secure-lz"
  resource_group_name = azurerm_resource_group.lz.name
  location            = azurerm_resource_group.lz.location
  tags                = { environment = "dev" }
}

resource "azurerm_container_app" "lz" {
  name                         = "ca-lz-${random_string.suffix.result}"
  resource_group_name          = azurerm_resource_group.lz.name
  container_app_environment_id = azurerm_container_app_environment.lz.id
  revision_mode                = "Single"
  tags                         = { environment = "dev" }

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.app.id]
  }

  secret {
    name                = "db-password"
    key_vault_secret_id = azurerm_key_vault_secret.demo.versionless_id
    identity            = azurerm_user_assigned_identity.app.id
  }

  template {
    min_replicas = 0
    max_replicas = 1

    container {
      name   = "app"
      image  = "mcr.microsoft.com/k8se/quickstart:latest"
      cpu    = 0.25
      memory = "0.5Gi"

      env {
        name        = "DB_PASSWORD"
        secret_name = "db-password"
      }
    }
  }

  ingress {
    external_enabled           = true
    target_port                = 80
    allow_insecure_connections = false

    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }

  depends_on = [azurerm_role_assignment.app_secrets_user]
}