"""Shared pieces: the Bedrock model and the A2A server wrapper."""

import os

from strands import Agent
from strands.models.bedrock import BedrockModel
from strands.multiagent.a2a import A2AServer

REGION = os.environ.get("AWS_REGION", "us-east-1")
MODEL_ID = os.environ.get("MODEL_ID", "us.amazon.nova-2-lite-v1:0")
# A whole course does not fit in the model's default output limit.
MAX_TOKENS = int(os.environ.get("MAX_TOKENS", "10000"))


def model() -> BedrockModel:
    return BedrockModel(model_id=MODEL_ID, region_name=REGION, max_tokens=MAX_TOKENS)


def serve(agent: Agent, port: int) -> None:
    """Serve the agent over A2A.

    Locally: on `port`. On AgentCore Runtime (ON_AGENTCORE=1): the A2A contract is
    port 9000, A2A at `/` and a `/ping` health check. PUBLIC_URL is the address the
    agent card advertises; on AgentCore it is the runtime's invocation URL.
    """
    import uvicorn

    on_agentcore = os.environ.get("ON_AGENTCORE") == "1"
    port = 9000 if on_agentcore else port
    public_url = os.environ.get("PUBLIC_URL", f"http://localhost:{port}/")
    server = A2AServer(agent=agent, host="0.0.0.0", port=port, http_url=public_url, serve_at_root=True)
    app = server.to_fastapi_app()

    @app.get("/ping")
    def ping():
        return {"status": "Healthy"}

    uvicorn.run(app, host="0.0.0.0", port=port)
