variable "location" {
  type    = string
  default = "francecentral"
}

variable "key_vault_secret_demo" {
  type        = string
  sensitive   = true
  description = "Demo secret value stored in Azure Key Vault"
}