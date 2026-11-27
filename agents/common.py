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
    host = os.environ.get("HOST", "0.0.0.0")
    public_url = os.environ.get("PUBLIC_URL", f"http://localhost:{port}/")
    A2AServer(agent=agent, host=host, port=port, http_url=public_url, serve_at_root=True).serve()
