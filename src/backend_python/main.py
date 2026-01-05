import os
import uvicorn
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel
from typing import List, Optional, Dict
from dotenv import load_dotenv
from fastapi.middleware.cors import CORSMiddleware
from azure.identity import DefaultAzureCredential
from azure.keyvault.secrets import SecretClient

# Agent Framework Imports
# Based on grep results:
# agent_framework._agents.ChatAgent
# agent_framework.azure._chat_client.AzureOpenAIChatClient
from agent_framework._agents import ChatAgent
from agent_framework.azure._chat_client import AzureOpenAIChatClient

load_dotenv()

app = FastAPI()

app.add_middleware(
    CORSMiddleware,
    allow_origins=["*"],
    allow_credentials=True,
    allow_methods=["*"],
    allow_headers=["*"],
)

# In-memory storage for agent instances/threads
# In this simple framework version, we might re-instantiate or store the agent.
sessions: Dict[str, ChatAgent] = {}

class ChatRequest(BaseModel):
    message: str
    sessionId: Optional[str] = None

class ChatResponse(BaseModel):
    role: str
    content: str
    sessionId: str

def get_secret(secret_name):
    kv_url = os.getenv("KEY_VAULT_URL")
    if not kv_url:
        print("Warning: KEY_VAULT_URL not set.")
        return None
    
    credential = DefaultAzureCredential()
    client = SecretClient(vault_url=kv_url, credential=credential)
    try:
        retrieved_secret = client.get_secret(secret_name)
        return retrieved_secret.value
    except Exception as e:
        print(f"Error fetching secret {secret_name}: {e}")
        return None

@app.post("/api/chat", response_model=ChatResponse)
async def chat_endpoint(request: ChatRequest):
    try:
        session_id = request.sessionId
        if not session_id:
            import uuid
            session_id = str(uuid.uuid4())

        # Fetch Key from Key Vault (MI Check)
        apim_key = get_secret("ApimSubscriptionKey") 
        if not apim_key:
             # Fallback to env for local dev
             apim_key = os.getenv("APIM_SUBSCRIPTION_KEY")

        if not apim_key:
            raise HTTPException(status_code=500, detail="APIM Key missing from KV and Env")

        apim_endpoint = os.getenv("APIM_ENDPOINT")
        # Ensure endpoint is full URL: https://<apim>.azure-api.net/openai
        
        # Initialize Client
        # Using AzureOpenAIChatClient with APIM details
        # We pass APIM key as api_key. 
        # CAUTION: If APIM expects 'Ocp-Apim-Subscription-Key', we might need to inject it via default_headers 
        # or rely on standard 'api-key' header if APIM policy maps it.
        # Assuming standard 'api-key' header behavior for OpenAI clients or we add header manually if client supports it.
        
        client = AzureOpenAIChatClient(
            azure_endpoint=apim_endpoint,
            api_key=apim_key,
            azure_deployment=os.getenv("AZURE_OPENAI_DEPLOYMENT_NAME") or "gpt-35-turbo",
            api_version=os.getenv("AZURE_OPENAI_API_VERSION") or "2023-05-15",
        )

        # Retrieve or Create Agent
        if session_id in sessions:
            agent = sessions[session_id]
        else:
            # Create a new Agent with instructions
            agent = ChatAgent(
                model=client, # Pass client as model/backend
                instructions="You are a helpful AI assistant."
            )
            sessions[session_id] = agent

        # Run Agent
        # agent.run() or agent.respond() - adapting to typical usage
        response_msg = await agent.run(request.message)
        
        # Handle response format
        content = str(response_msg)
        if hasattr(response_msg, 'content'):
            content = response_msg.content
        elif isinstance(response_msg, dict) and 'content' in response_msg:
             content = response_msg['content']

        return ChatResponse(
            role="assistant",
            content=content,
            sessionId=session_id
        )

    except Exception as e:
        print(f"Error: {e}")
        raise HTTPException(status_code=500, detail=str(e))

if __name__ == "__main__":
    uvicorn.run("main:app", host="0.0.0.0", port=8000, reload=True)
