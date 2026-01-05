resource "random_id" "suffix" {
  byte_length = 4
}

locals {
  name_suffix = "${var.prefix}-${random_id.suffix.hex}"
}

data "azurerm_client_config" "current" {}

# 1. Resource Group
resource "azurerm_resource_group" "rg" {
  name     = "rg-${local.name_suffix}"
  location = var.location
}

# 2. Networking
resource "azurerm_virtual_network" "vnet" {
  name                = "vnet-${local.name_suffix}"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  address_space       = ["10.0.0.0/16"]
}

resource "azurerm_subnet" "snet_aca" {
  name                 = "snet-aca"
  resource_group_name  = azurerm_resource_group.rg.name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = ["10.0.0.0/23"]
  
  delegation {
    name = "Microsoft.App/environments"
    service_delegation {
      name    = "Microsoft.App/environments"
      actions = ["Microsoft.Network/virtualNetworks/subnets/join/action"]
    }
  }
}

# 3. Azure Container Registry
resource "azurerm_container_registry" "acr" {
  name                = "acr${random_id.suffix.hex}"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  sku                 = "Basic"
  admin_enabled       = true
}

# 4. Key Vault
resource "azurerm_key_vault" "kv" {
  name                        = "kv-${local.name_suffix}"
  location                    = azurerm_resource_group.rg.location
  resource_group_name         = azurerm_resource_group.rg.name
  enabled_for_disk_encryption = true
  tenant_id                   = data.azurerm_client_config.current.tenant_id
  soft_delete_retention_days  = 7
  purge_protection_enabled    = false
  sku_name                    = "standard"

  access_policy {
    tenant_id = data.azurerm_client_config.current.tenant_id
    object_id = data.azurerm_client_config.current.object_id
    key_permissions = ["Get",]
    secret_permissions = ["Get", "List", "Set", "Delete"]
  }
}

# 5. Azure AI Search
resource "azurerm_search_service" "search" {
  name                = "search-${local.name_suffix}"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  sku                 = "basic" 
}

# 6. Azure OpenAI
resource "azurerm_cognitive_account" "openai" {
  name                = "openai-${local.name_suffix}"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  kind                = "OpenAI"
  sku_name            = "S0"
  custom_sub_domain_name = "openai-${local.name_suffix}"
}

resource "azurerm_cognitive_deployment" "gpt" {
  name                 = "gpt-35-turbo"
  cognitive_account_id = azurerm_cognitive_account.openai.id
  model {
    format  = "OpenAI"
    name    = "gpt-35-turbo"
    version = "0613"
  }
  scale {
    type = "Standard"
  }
}

# 7. APIM (Consumption)
resource "azurerm_api_management" "apim" {
  name                = "apim-${local.name_suffix}"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  publisher_name      = "Contoso"
  publisher_email     = "admin@contoso.com"
  sku_name            = "Consumption_0"
  
  identity {
    type = "SystemAssigned"
  }
}

# APIM Backend & API
resource "azurerm_api_management_backend" "openai_backend" {
  name                = "openai-backend"
  resource_group_name = azurerm_resource_group.rg.name
  api_management_name = azurerm_api_management.apim.name
  protocol            = "http"
  url                 = "${azurerm_cognitive_account.openai.endpoint}openai"
}

resource "azurerm_api_management_api" "openai_api" {
  name                = "openai-api"
  resource_group_name = azurerm_resource_group.rg.name
  api_management_name = azurerm_api_management.apim.name
  revision            = "1"
  display_name        = "OpenAI API"
  path                = "openai"
  protocols           = ["https"]
  subscription_required = true
}

resource "azurerm_api_management_api_policy" "openai_policy" {
  api_name            = azurerm_api_management_api.openai_api.name
  api_management_name = azurerm_api_management.apim.name
  resource_group_name = azurerm_resource_group.rg.name
  xml_content = <<XML
<policies>
    <inbound>
        <base />
        <authentication-managed-identity resource="https://cognitiveservices.azure.com" output-token-variable-name="msi-access-token" ignore-error="false" />
        <set-header name="Authorization" exists-action="override">
            <value>@("Bearer " + (string)context.Variables["msi-access-token"])</value>
        </set-header>
        <set-backend-service backend-id="${azurerm_api_management_backend.openai_backend.name}" />
    </inbound>
    <backend>
        <base />
    </backend>
    <outbound>
        <base />
    </outbound>
    <on-error>
        <base />
    </on-error>
</policies>
XML
}

resource "azurerm_api_management_subscription" "rag_app_subscription" {
  api_management_name = azurerm_api_management.apim.name
  resource_group_name = azurerm_resource_group.rg.name
  user_id             = null 
  product_id          = null 
  api_id              = "/apis/${azurerm_api_management_api.openai_api.name}"
  display_name        = "RAG App Subscription"
  state               = "active"
}

resource "azurerm_key_vault_secret" "apim_key" {
  name         = "ApimSubscriptionKey"
  value        = azurerm_api_management_subscription.rag_app_subscription.primary_key
  key_vault_id = azurerm_key_vault.kv.id
  
  # Ensure the deployer has permission to set the secret
  depends_on = [ azurerm_key_vault.kv ] 
}


# 8. ACA Environment
resource "azurerm_container_app_environment" "aca_env" {
  name                       = "aca-env-${local.name_suffix}"
  location                   = azurerm_resource_group.rg.location
  resource_group_name        = azurerm_resource_group.rg.name
  infrastructure_subnet_id   = azurerm_subnet.snet_aca.id
}

# 9. ACA App
# 9. ACA Apps

# Backend App
resource "azurerm_container_app" "backend_app" {
  name                         = "backend-${local.name_suffix}"
  container_app_environment_id = azurerm_container_app_environment.aca_env.id
  resource_group_name          = azurerm_resource_group.rg.name
  revision_mode                = "Single"

  identity {
    type = "SystemAssigned"
  }

  registry {
    server               = azurerm_container_registry.acr.login_server
    username             = azurerm_container_registry.acr.admin_username
    password_secret_name = "acr-password"
  }

  secret {
    name  = "acr-password"
    value = azurerm_container_registry.acr.admin_password
  }

  secret {
    name                = "apim-key"
    key_vault_secret_id = azurerm_key_vault_secret.apim_key.id
    identity            = "System"
  }

  template {
    container {
      name   = "rag-backend"
      image  = "rag-backend-python:v1" # Placeholder for actual image
      cpu    = 0.5
      memory = "1.0Gi"
      
      env {
        name  = "KEY_VAULT_URL"
        value = azurerm_key_vault.kv.vault_uri
      }
      env {
        name  = "AZURE_SEARCH_ENDPOINT"
        value = "https://${azurerm_search_service.search.name}.search.windows.net"
      }
      env {
        name  = "APIM_ENDPOINT"
        value = "${azurerm_api_management.apim.gateway_url}/openai"
      }
      env {
        name  = "AZURE_OPENAI_DEPLOYMENT_NAME"
        value = "gpt-35-turbo"
      }
    }
  }

  ingress {
    external_enabled = true
    target_port      = 8000 # Python FastAPI port
    traffic_weight {
      percentage = 100
      latest_revision = true
    }
  }
}

# Frontend App
resource "azurerm_container_app" "frontend_app" {
  name                         = "frontend-${local.name_suffix}"
  container_app_environment_id = azurerm_container_app_environment.aca_env.id
  resource_group_name          = azurerm_resource_group.rg.name
  revision_mode                = "Single"

  registry {
    server               = azurerm_container_registry.acr.login_server
    username             = azurerm_container_registry.acr.admin_username
    password_secret_name = "acr-password"
  }

  secret {
    name  = "acr-password"
    value = azurerm_container_registry.acr.admin_password
  }

  template {
    container {
      name   = "rag-frontend"
      image  = "mcr.microsoft.com/azuredocs/containerapps-helloworld:latest"
      cpu    = 0.5
      memory = "1.0Gi"
      
      env {
        name  = "VITE_API_BASE_URL" # Frontend needs to know where backend is
        value = "https://${azurerm_container_app.backend_app.latest_revision_fqdn}" 
      }
    }
  }

  ingress {
    external_enabled = true
    target_port      = 80 # Serving static files
    traffic_weight {
      percentage = 100
      latest_revision = true
    }
  }
}

# 10. Role Assignments

# ACA -> Key Vault (Secrets User)
resource "azurerm_role_assignment" "aca_kv_user" {
  scope                = azurerm_key_vault.kv.id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_container_app.backend_app.identity[0].principal_id
}

# ACA -> AI Search (Search Index Data Reader)
resource "azurerm_role_assignment" "aca_search_reader" {
  scope                = azurerm_search_service.search.id
  role_definition_name = "Search Index Data Reader" 
  principal_id         = azurerm_container_app.backend_app.identity[0].principal_id
}

resource "azurerm_role_assignment" "aca_search_contributor" {
  scope                = azurerm_search_service.search.id
  role_definition_name = "Search Service Contributor"
  principal_id         = azurerm_container_app.backend_app.identity[0].principal_id
}

# APIM -> OpenAI (Cognitive Services OpenAI User)
resource "azurerm_role_assignment" "apim_openai_user" {
  scope                = azurerm_cognitive_account.openai.id
  role_definition_name = "Cognitive Services OpenAI User"
  principal_id         = azurerm_api_management.apim.identity[0].principal_id
}

# Outputs
output "acr_login_server" {
  value = azurerm_container_registry.acr.login_server
}
output "apim_url" {
  value = azurerm_api_management.apim.gateway_url
}
output "backend_url" { value = azurerm_container_app.backend_app.latest_revision_fqdn }
output "frontend_url" { value = azurerm_container_app.frontend_app.latest_revision_fqdn }
