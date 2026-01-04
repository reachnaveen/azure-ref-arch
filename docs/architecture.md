# System Architecture

## Overview

The Azure RAG (Retrieval-Augmented Generation) Chat Application is built on a microservices-based architecture hosted on Azure Container Apps. It leverages Azure's PaaS offerings for AI, security, and search.

## System Context Diagram

This diagram shows the high-level interaction between the User and the Azure System.

```mermaid
graph LR
    User[User] -- HTTPS --> ACA[Azure Container App\n(RAG Application)]
    ACA -- Managed Identity --> AzureServices[Azure PaaS Services\n(OpenAI, Search, KV)]
```

## Container (Component) Diagram

This diagram details the internal components and their secure interactions.

```mermaid
C4Container
    title Container Diagram for Azure RAG Chat App

    Person(user, "User", "Interacts with the Chat UI")

    Container_Boundary(caa, "Azure Container Apps Environment") {
        Container(frontend, "Frontend", "React/Vite", "Serves the UI and proxies API calls")
        Container(backend, "Backend", "Node.js/Express", "Handles API logic, orchestrates RAG flow")
    }

    System_Boundary(azure_paas, "Azure PaaS Layer") {
        System(keyvault, "Azure Key Vault", "Stores secrets like APIM Subscription Keys")
        System(aisearch, "Azure AI Search", "Vector database for document retrieval")
        System(apim, "Azure API Management", "Gateway for OpenAI with policy enforcement")
        System(openai, "Azure OpenAI", "LLM (GPT-3.5/4)")
        System(acr, "Azure Container Registry", "Stores container images")
    }

    Rel(user, frontend, "Uses", "HTTPS")
    Rel(frontend, backend, "API Calls", "HTTP (Internal)")
    
    Rel(backend, keyvault, "Retrieves Secrets", "Managed Identity")
    Rel(backend, aisearch, "Queries Documents", "Managed Identity")
    Rel(backend, apim, "Sends Prompts", "HTTPS + Sub Key")
    
    Rel(apim, openai, "Forwards Request", "Managed Identity (Back-end auth)")
    Rel(caa, acr, "Pulls Images", "Managed Identity")

    UpdateLayoutConfig($c4ShapeInRow="3", $c4BoundaryInRow="1")
```

## Data Flow Description

1.  **Request Ingestion**:
    -   The user sends a chat message via the **Frontend**.
    -   The request is proxied to the **Backend** API (`/api/chat`).

2.  **Context Retrieval (RAG)**:
    -   The **Backend** connects to **Azure AI Search** using its **Managed Identity**.
    -   It searches the vector index for relevant document chunks based on the user's query.

3.  **Prompt Construction**:
    -   The backend combines the system prompt, the retrieved context (from AI Search), and the user's message.

4.  **LLM Interaction**:
    -   The backend needs to call OpenAI. Instead of calling it directly, it calls **Azure API Management**.
    -   To authenticate with APIM, it retrieves the `APIM_SUBSCRIPTION_KEY` from **Azure Key Vault** (accessing KV via Managed Identity).
    -   The request is sent to APIM.

5.  **Secure Gateway**:
    -   **APIM** receives the request.
    -   It validates the Subscription Key.
    -   It uses its own **Managed Identity** to obtain an access token for **Azure OpenAI**.
    -   It forwards the request to the OpenAI endpoint with the Authorization header.

6.  **Response**:
    -   OpenAI generates the completion.
    -   The response flows back through APIM -> Backend -> Frontend -> User.
