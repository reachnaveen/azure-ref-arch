#!/bin/bash

# Azure RAG Chat Deployment Script (Split Architecture)
# Usage: ./cli_deploy.sh
# Prerequisites: az login, jq

# --- Configuration ---
RANDOM_ID=$((RANDOM % 9000 + 1000))
LOCATION="eastus"
GRP_NAME="rg-ragchat-cli-${RANDOM_ID}"
ACR_NAME="acr${RANDOM_ID}"
KV_NAME="kv-ragchat-${RANDOM_ID}"
SEARCH_NAME="search-ragchat-${RANDOM_ID}"
OPENAI_NAME="openai-ragchat-${RANDOM_ID}"
APIM_NAME="apim-ragchat-${RANDOM_ID}"
ACA_ENV_NAME="aca-env-${RANDOM_ID}"
BACKEND_APP_NAME="backend-ragchat"
FRONTEND_APP_NAME="frontend-ragchat"
VNET_NAME="vnet-ragchat"

echo "Using Resource Group: $GRP_NAME"
echo "Location: $LOCATION"

# --- 1. Resource Group ---
echo "Creating Resource Group..."
az group create --name $GRP_NAME --location $LOCATION

# --- 2. Networking ---
echo "Creating VNet and Subnet..."
az network vnet create --name $VNET_NAME --resource-group $GRP_NAME --address-prefixes 10.0.0.0/16 --subnet-name snet-aca --subnet-prefixes 10.0.0.0/23
az network vnet subnet update --name snet-aca --resource-group $GRP_NAME --vnet-name $VNET_NAME --delegations Microsoft.App/environments
SUBNET_ID=$(az network vnet subnet show --name snet-aca --resource-group $GRP_NAME --vnet-name $VNET_NAME --query id -o tsv)

# --- 3. ACR ---
echo "Creating ACR..."
az acr create --name $ACR_NAME --resource-group $GRP_NAME --sku Basic --admin-enabled true

# --- 4. Key Vault ---
echo "Creating Key Vault..."
az keyvault create --name $KV_NAME --resource-group $GRP_NAME --location $LOCATION

# --- 5. AI Search ---
echo "Creating AI Search..."
az search service create --name $SEARCH_NAME --resource-group $GRP_NAME --sku basic

# --- 6. OpenAI ---
echo "Creating Azure OpenAI..."
az cognitiveservices account create --name $OPENAI_NAME --resource-group $GRP_NAME --kind OpenAI --sku S0 --location $LOCATION --custom-domain $OPENAI_NAME
echo "Deploying GPT Model..."
az cognitiveservices account deployment create --name $OPENAI_NAME --resource-group $GRP_NAME --deployment-name gpt-35-turbo --model-name gpt-35-turbo --model-version "0613" --model-format OpenAI

# --- 7. APIM ---
echo "Creating APIM (This usually takes 20-30 mins)..."
az apim create --name $APIM_NAME --resource-group $GRP_NAME --location $LOCATION --publisher-name Contoso --publisher-email admin@contoso.com --sku-name Consumption --enable-managed-identity true
echo "Configuring APIM Backend..."
OPENAI_ENDPOINT=$(az cognitiveservices account show --name $OPENAI_NAME --resource-group $GRP_NAME --query properties.endpoint -o tsv)
az apim backend create --name "openai-backend" --resource-group $GRP_NAME --service-name $APIM_NAME --url "${OPENAI_ENDPOINT}openai" --protocol http 

echo "Creating APIM API..."
az apim api create --service-name $APIM_NAME --resource-group $GRP_NAME --api-id "openai-api" --display-name "OpenAI API" --path "openai" --protocols https --subscription-required true

echo "Applying APIM Policy..."
cat <<EOF > policy.xml
<policies>
    <inbound>
        <base />
        <authentication-managed-identity resource="https://cognitiveservices.azure.com" output-token-variable-name="msi-access-token" ignore-error="false" />
        <set-header name="Authorization" exists-action="override">
            <value>@("Bearer " + (string)context.Variables["msi-access-token"])</value>
        </set-header>
        <set-backend-service backend-id="openai-backend" />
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
EOF
az apim api policy create --service-name $APIM_NAME --resource-group $GRP_NAME --api-id "openai-api" --xml-content @policy.xml
rm policy.xml

# Get APIM Subscription Key
echo "Getting APIM Key..."
az apim api subscription create --service-name $APIM_NAME --resource-group $GRP_NAME --api-id "openai-api" --display-name "RAG App Sub" --state active --subscription-id "rag-sub"
APIM_KEY=$(az apim api subscription show --service-name $APIM_NAME --resource-group $GRP_NAME --subscription-id "rag-sub" --query primaryKey -o tsv)
APIM_GATEWAY_URL=$(az apim show --name $APIM_NAME --resource-group $GRP_NAME --query gatewayUrl -o tsv)

# Store Secret in KeyVault
echo "Storing Secret in KeyVault..."
az keyvault secret set --vault-name $KV_NAME --name "ApimSubscriptionKey" --value "$APIM_KEY"

# --- 8. ACA Environment ---
echo "Creating ACA Environment..."
az containerapp env create --name $ACA_ENV_NAME --resource-group $GRP_NAME --location $LOCATION --infrastructure-subnet-resource-id $SUBNET_ID

# --- 9. Build and Deploy Apps ---
ACR_SERVER=$(az acr show --name $ACR_NAME --resource-group $GRP_NAME --query loginServer -o tsv)
ACR_USER=$(az acr credential show --name $ACR_NAME --resource-group $GRP_NAME --query username -o tsv)
ACR_PASS=$(az acr credential show --name $ACR_NAME --resource-group $GRP_NAME --query "passwords[0].value" -o tsv)
VAULT_URI=$(az keyvault show --name $KV_NAME --resource-group $GRP_NAME --query properties.vaultUri -o tsv)
SEARCH_ENDPOINT="https://${SEARCH_NAME}.search.windows.net"

# Backend App
echo "Creating Backend Container App (Python)..."
az containerapp create \
  --name $BACKEND_APP_NAME \
  --resource-group $GRP_NAME \
  --environment $ACA_ENV_NAME \
  --image mcr.microsoft.com/azuredocs/containerapps-helloworld:latest \
  --target-port 8000 \
  --ingress external \
  --min-replicas 1 \
  --max-replicas 1 \
  --enable-managed-identity true \
  --registry-server $ACR_SERVER \
  --registry-username $ACR_USER \
  --registry-password $ACR_PASS \
  --secrets "acr-password=$ACR_PASS" "apim-key=keyvaultref:${VAULT_URI}secrets/ApimSubscriptionKey" \
  --env-vars "KEY_VAULT_URL=$VAULT_URI" "AZURE_SEARCH_ENDPOINT=$SEARCH_ENDPOINT" "APIM_ENDPOINT=${APIM_GATEWAY_URL}/openai" "APIM_SUBSCRIPTION_KEY=secretref:apim-key" "AZURE_OPENAI_DEPLOYMENT_NAME=gpt-35-turbo"

BACKEND_URL=$(az containerapp show --name $BACKEND_APP_NAME --resource-group $GRP_NAME --query properties.configuration.ingress.fqdn -o tsv)

# Frontend App
echo "Creating Frontend Container App..."
az containerapp create \
  --name $FRONTEND_APP_NAME \
  --resource-group $GRP_NAME \
  --environment $ACA_ENV_NAME \
  --image mcr.microsoft.com/azuredocs/containerapps-helloworld:latest \
  --target-port 80 \
  --ingress external \
  --min-replicas 1 \
  --max-replicas 1 \
  --registry-server $ACR_SERVER \
  --registry-username $ACR_USER \
  --registry-password $ACR_PASS \
  --secrets "acr-password=$ACR_PASS" \
  --env-vars "VITE_API_BASE_URL=https://$BACKEND_URL"

# --- 10. RBAC Assignments ---
echo "Assigning Roles..."
BACKEND_PRINCIPAL_ID=$(az containerapp show --name $BACKEND_APP_NAME --resource-group $GRP_NAME --query identity.principalId -o tsv)
APIM_PRINCIPAL_ID=$(az apim show --name $APIM_NAME --resource-group $GRP_NAME --query identity.principalId -o tsv)

# Backend -> KV
az role assignment create --assignee $BACKEND_PRINCIPAL_ID --role "Key Vault Secrets User" --scope "/subscriptions/$(az account show --query id -o tsv)/resourceGroups/$GRP_NAME/providers/Microsoft.KeyVault/vaults/$KV_NAME"

# Backend -> Search
az role assignment create --assignee $BACKEND_PRINCIPAL_ID --role "Search Index Data Reader" --scope "/subscriptions/$(az account show --query id -o tsv)/resourceGroups/$GRP_NAME/providers/Microsoft.Search/searchServices/$SEARCH_NAME"
az role assignment create --assignee $BACKEND_PRINCIPAL_ID --role "Search Service Contributor" --scope "/subscriptions/$(az account show --query id -o tsv)/resourceGroups/$GRP_NAME/providers/Microsoft.Search/searchServices/$SEARCH_NAME"

# APIM -> OpenAI
az role assignment create --assignee $APIM_PRINCIPAL_ID --role "Cognitive Services OpenAI User" --scope "/subscriptions/$(az account show --query id -o tsv)/resourceGroups/$GRP_NAME/providers/Microsoft.CognitiveServices/accounts/$OPENAI_NAME"

echo "--------------------------------------------------"
echo "Deployment Complete!"
echo "Backend URL: https://$BACKEND_URL"
echo "Frontend URL: https://$(az containerapp show --name $FRONTEND_APP_NAME --resource-group $GRP_NAME --query properties.configuration.ingress.fqdn -o tsv)"
echo "ACR Login Server: $ACR_SERVER"
echo "--------------------------------------------------"
