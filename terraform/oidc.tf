data "azurerm_client_config" "current" {}

resource "azurerm_user_assigned_identity" "github_cd" {
  name                = "id-github-actions-cd"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
}

resource "azurerm_federated_identity_credential" "github_main" {
  name                = "github-actions-main"
  resource_group_name = azurerm_resource_group.rg.name
  parent_id           = azurerm_user_assigned_identity.github_cd.id
  audience            = ["api://AzureADTokenExchange"]
  issuer              = "https://token.actions.githubusercontent.com"
  subject             = "repo:brozhko@185203954/lab-app@1455822198:ref:refs/heads/main"
}

resource "azurerm_role_assignment" "github_acr_push" {
  scope                = azurerm_container_registry.acr.id
  role_definition_name = "AcrPush"
  principal_id         = azurerm_user_assigned_identity.github_cd.principal_id
}

resource "azurerm_role_assignment" "github_aca_contributor" {
  scope                = azurerm_container_app.api.id
  role_definition_name = "Contributor"
  principal_id         = azurerm_user_assigned_identity.github_cd.principal_id
}

resource "azurerm_role_assignment" "github_rg_reader" {
  scope                = azurerm_resource_group.rg.id
  role_definition_name = "Reader"
  principal_id         = azurerm_user_assigned_identity.github_cd.principal_id
}

resource "azurerm_role_assignment" "github_mi_operator" {
  scope                = azurerm_user_assigned_identity.aca_acr_pull.id
  role_definition_name = "Managed Identity Operator"
  principal_id         = azurerm_user_assigned_identity.github_cd.principal_id
}
