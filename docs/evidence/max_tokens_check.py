"""The content builder's prompt on Nova 2 Lite with and without an explicit max_tokens.

Same research input for both: the researcher's web_search on "Curling".
"""
import sys
import time

sys.path.insert(0, "/app/agents")
from strands import Agent  # noqa: E402
from strands.models.bedrock import BedrockModel  # noqa: E402

import content_builder as cb  # noqa: E402
from common import MODEL_ID, REGION  # noqa: E402
from researcher import web_search  # noqa: E402

research = web_search(query="Curling comprehensive course")
task = f"Original Task: Create a comprehensive course on: Curling\n\nFrom researcher:\n  - Agent: {research}"
print("python", sys.version.split()[0], "| model", MODEL_ID)
for label, kwargs in [("default limit", {}), ("max_tokens=10000", {"max_tokens": 10000})]:
    agent = Agent(model=BedrockModel(model_id=MODEL_ID, region_name=REGION, **kwargs),
                  system_prompt=cb.content_builder.system_prompt, callback_handler=None)
    t = time.time()
    try:
        r = agent(task)
        print(f"{label}: stop={r.stop_reason} output_tokens={r.metrics.accumulated_usage['outputTokens']} secs={time.time() - t:.1f}")
    except Exception as e:
        print(f"{label}: {type(e).__name__}: {str(e)[:120]}")
