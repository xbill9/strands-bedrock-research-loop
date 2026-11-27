"""A stand-in judge that fails every submission, to exercise the fail path of the loop.

Serve it on 8012 and point the orchestrator's JUDGE_URL at it: the researcher should
run MAX_ROUNDS times, the judge MAX_ROUNDS times, and the content builder never.
"""
import sys

sys.path.insert(0, "/app/agents")
from strands import Agent  # noqa: E402

from common import model, serve  # noqa: E402

stub = Agent(
    name="judge",
    description="Stand-in judge that fails every submission.",
    model=model(),
    system_prompt='Reply with exactly this JSON and nothing else: {"status": "fail", "feedback": "Add more detail on the rules."}',
    callback_handler=None,
)

if __name__ == "__main__":
    serve(stub, 8012)
