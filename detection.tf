variable "alert_email" {
  type = string
}

resource "azurerm_monitor_activity_log_alert" "policy_tamper" {
  name                = "alert-policy-assignment-deleted"
  resource_group_name = azurerm_resource_group.lz.name
  scopes              = [azurerm_resource_group.lz.id]
  description         = "Un garde-fou Azure Policy a ete supprime"
  location            = "global"
  tags                = { environment = "dev" }

  criteria {
    category       = "Administrative"
    operation_name = "Microsoft.Authorization/policyAssignments/delete"
  }

  action {
    action_group_id = azurerm_monitor_action_group.security.id
  }
}

resource "azurerm_monitor_action_group" "security" {
  name                = "ag-security-alerts"
  resource_group_name = azurerm_resource_group.lz.name
  short_name          = "secalert"
  tags                = { environment = "dev" }

  email_receiver {
    name                    = "owner"
    email_address           = var.alert_email
    use_common_alert_schema = true
  }
}