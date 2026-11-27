"""Orchestrator: ADK's SequentialAgent(LoopAgent(researcher, judge, checker), builder)
as one Strands graph over three remote A2A agents.

    researcher -> judge --fail--> researcher   (at most MAX_ROUNDS rounds)
                  judge --pass--> content_builder <--pass-- researcher

The pass edge from the researcher hands the research itself to the builder;
the builder runs once the judge passes, or never if every round fails.
"""
import json
import os
import sys
import time

from strands.agent.a2a_agent import A2AAgent
from strands.multiagent import GraphBuilder

MAX_ROUNDS = int(os.environ.get("MAX_ROUNDS", "3"))  # ADK LoopAgent max_iterations=3


def remote(name: str, default_url: str) -> A2AAgent:
    return A2AAgent(endpoint=os.environ.get(f"{name.upper()}_URL", default_url), name=name)


def verdict(state) -> str:
    """'pass' or 'fail' from the judge's latest JSON reply, as ADK's EscalationChecker read it."""
    node = state.results.get("judge")
    if node is None:
        return "none"
    text = str(node.result).strip()
    try:
        return json.loads(text[text.index("{"): text.rindex("}") + 1]).get("status", "fail")
    except ValueError:
        return "pass" if '"status": "pass"' in text or '"status":"pass"' in text else "fail"


passed = lambda state: verdict(state) == "pass"
failed = lambda state: verdict(state) == "fail"


def build_graph():
    b = GraphBuilder()
    b.add_node(remote("researcher", "http://localhost:8001/"), "researcher")
    b.add_node(remote("judge", "http://localhost:8002/"), "judge")
    b.add_node(remote("content_builder", "http://localhost:8003/"), "content_builder")
    b.add_edge("researcher", "judge")
    b.add_edge("judge", "researcher", condition=failed)
    b.add_edge("judge", "content_builder", condition=passed)
    b.add_edge("researcher", "content_builder", condition=passed)
    b.set_entry_point("researcher")
    b.set_max_node_executions(2 * MAX_ROUNDS + 1)
    b.reset_on_revisit(True)
    return b.build()


def main(topic: str) -> None:
    graph = build_graph()
    t0 = time.time()
    result = graph(topic)
    total = time.time() - t0
    print(f"status={result.status} total_s={total:.1f} order={[n.node_id for n in result.execution_order]}")
    for n in result.execution_order:
        print(f"  {n.node_id:16s} {n.execution_time / 1000:6.1f} s")
    print(f"judge_verdict={verdict(graph.state)}")
    course = result.results.get("content_builder")
    text = str(course.result).strip() if course else ""
    # A2AAgent hands a remote failure back as an ordinary reply with this text.
    if text == "Agent execution failed":
        print("content_builder FAILED on the remote side")
        sys.exit(1)
    print("\n" + (text or "(no course: the judge never passed the research)"))


if __name__ == "__main__":
    main(" ".join(sys.argv[1:]) or "Curling")
