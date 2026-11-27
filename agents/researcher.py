"""Researcher: ADK's google_search becomes Amazon Nova Web Grounding.

Strands does not handle Bedrock server-side tools (it tries to run `nova_grounding`
as a local tool), so grounding runs inside an ordinary Strands tool that calls
Converse directly and returns the text with its cited URLs.
"""

import logging
import time

import boto3
from strands import Agent, tool

from common import MODEL_ID, REGION, model, serve

_bedrock = boto3.client("bedrock-runtime", region_name=REGION)
logging.basicConfig(level=logging.INFO)
log = logging.getLogger("researcher")


@tool
def web_search(query: str) -> str:
    """Search the web and return a grounded answer with its source URLs.

    Args:
        query: What to look up.
    """
    t0 = time.time()
    resp = _bedrock.converse(
        modelId=MODEL_ID,
        messages=[{"role": "user", "content": [{"text": query}]}],
        toolConfig={"tools": [{"systemTool": {"name": "nova_grounding"}}]},
    )
    text, urls = [], []
    for block in resp["output"]["message"]["content"]:
        if "text" in block:
            text.append(block["text"])
        for c in block.get("citationsContent", {}).get("citations", []):
            url = c.get("location", {}).get("web", {}).get("url")
            if url and url not in urls:
                urls.append(url)
    log.info("web_search query=%r sources=%d secs=%.1f", query, len(urls), time.time() - t0)
    return "".join(text) + "\n\nSources:\n" + "\n".join(f"- {u}" for u in urls)


researcher = Agent(
    name="researcher",
    model=model(),
    description="Gathers information on a topic using web search.",
    system_prompt="""
    You are an expert researcher. Your goal is to find comprehensive and accurate information on the user's topic.
    Summarize your findings clearly.
    If you receive feedback that your research is insufficient, use the feedback to refine your next search.
    DO NOT output any function calls. Provide your research directly as text.
    """,
    tools=[web_search],
    callback_handler=None,
)

if __name__ == "__main__":
    serve(researcher, 8001)
