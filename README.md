# Azure RAG Chat Application

## Overview

This project is a Retrieval-Augmented Generation (RAG) chat application designed to be deployed on **Azure Container Apps (ACA)**. It demonstrates a secure enterprise architecture using:

- **React + Vite** for the frontend.
- **Node.js (Express)** for the backend.
- **Azure OpenAI** for LLM capabilities.
- **Azure AI Search** for document retrieval.
- **Azure API Management (APIM)** for secure access to OpenAI.
- **Managed Identities** for zero-trust authentication between services.

## Architecture

1.  **User** interacts with the React Frontend.
2.  **Frontend** sends requests to the Node.js Backend (hosted in ACA).
3.  **Backend** uses **Managed Identity** to:
    -   Query **Azure AI Search** for relevant documents.
    -   Securely retrieve secrets (like APIM keys) from **Azure Key Vault**.
4.  **Backend** sends the prompt + context to **Azure API Management (APIM)**.
5.  **APIM** enforces policies and forwards the request to **Azure OpenAI**.

## Prerequisites

-   [Azure CLI](https://learn.microsoft.com/en-us/cli/azure/install-azure-cli)
-   [Node.js](https://nodejs.org/) (v18+)
-   [Docker](https://www.docker.com/) (Optional, for container testing)
-   [Terraform](https://www.terraform.io/) (Optional, if deploying via IaC)

## Local Development Setup

### 1. Backend Setup

The backend serves the API and the static frontend files.

1.  Navigate to the backend directory:
    ```bash
    cd src/backend
    ```
2.  Install dependencies:
    ```bash
    npm install
    ```
3.  Create a `.env` file for local config (for cloud runs, these are set via App Settings):
    ```ini
    PORT=8080
    AZURE_SEARCH_ENDPOINT=<your-search-endpoint>
    APIM_ENDPOINT=<your-apim-endpoint>
    APIM_SUBSCRIPTION_KEY=<your-apim-key>
    ```
4.  Start the backend:
    ```bash
    npm run dev
    ```

### 2. Frontend Setup

The frontend is a Vite app that proxies API calls to the backend.

1.  Navigate to the frontend directory:
    ```bash
    cd src/frontend
    ```
2.  Install dependencies:
    ```bash
    npm install
    ```
3.  Start the dev server:
    ```bash
    npm run dev
    ```
    Access the app at `http://localhost:5173`. The calls to `/api` will be proxied to `localhost:8080`.

## Deployment

### Option 1: Quick Start Script (CLI)

The `cli_deploy.sh` script automates the creation of all Azure resources, including Resource Groups, VNet, ACR, Key Vault, AI Search, OpenAI, and APIM.

1.  Log in to Azure:
    ```bash
    az login
    ```
2.  Run the deployment script:
    ```bash
    chmod +x cli_deploy.sh
    ./cli_deploy.sh
    ```
    _Note: This process may take 20-30 minutes due to APIM and OpenAI provisioning times._

### Option 2: Terraform

Alternatively, you can use the Terraform configuration in the `terraform/` directory for a valid Infrastructure as Code (IaC) approach.

1.  Navigate to the terraform directory:
    ```bash
    cd terraform
    ```
2.  Initialize and apply:
    ```bash
    terraform init
    terraform apply
    ```

## Build & Production

To build the project for production deployment (which the Dockerfile handles):

1.  **Frontend**: Builds static files to `src/backend/public`.
    ```bash
    cd src/frontend
    npm run build
    ```
2.  **Backend**: Serves the static content from `public/`.
