output "public_url" {
  description = "Public URL of the Application Gateway (entry point)"
  value       = "http://${azurerm_public_ip.appgw.ip_address}"
}

output "internal_app_fqdn" {
  description = "Internal FQDN of the Container App (not publicly reachable)"
  value       = azurerm_container_app.api.ingress[0].fqdn
}

output "acr_name" {
  value = azurerm_container_registry.acr.name
}

output "acr_login_server" {
  value = azurerm_container_registry.acr.login_server
}

output "azure_client_id" {
  description = "Client ID for GitHub Actions OIDC login"
  value       = azurerm_user_assigned_identity.github_cd.client_id
}

output "azure_tenant_id" {
  description = "Tenant ID for GitHub Actions OIDC login"
  value       = data.azurerm_client_config.current.tenant_id
}

output "azure_subscription_id" {
  description = "Subscription ID for GitHub Actions OIDC login"
  value       = data.azurerm_client_config.current.subscription_id
}
