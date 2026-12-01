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
    """A remote agent: on AgentCore if <NAME>_ARN is set (SigV4-signed), else plain HTTP."""
    arn = os.environ.get(f"{name.upper()}_ARN")
    if not arn:
        return A2AAgent(endpoint=os.environ.get(f"{name.upper()}_URL", default_url), name=name)
    import boto3
    from a2a.client import ClientConfig

    from sigv4 import runtime_url, signed_client

    region = arn.split(":")[3]
    http, _ = signed_client(boto3.Session(region_name=region), region, timeout=300.0)
    return A2AAgent(endpoint=runtime_url(arn, region), name=name, client_config=ClientConfig(httpx_client=http))


# A2AAgent hands a remote failure back as an ordinary reply with this text.
REMOTE_FAILURE = "Agent execution failed"


def read_verdict(text: str) -> str:
    """'pass' or 'fail' from a judge reply, as ADK's EscalationChecker read it; 'error' if the judge call failed.

    An unreadable reply counts as 'fail'. 'error' matches neither edge, so the graph stops there
    instead of re-running the research as if the judge had rejected it.
    """
    if text == REMOTE_FAILURE:
        return "error"
    try:
        return json.loads(text[text.index("{") : text.rindex("}") + 1]).get("status", "fail")
    except ValueError:
        return "pass" if '"status": "pass"' in text or '"status":"pass"' in text else "fail"


def verdict(state) -> str:
    """The verdict in the judge's latest reply."""
    node = state.results.get("judge")
    return "none" if node is None else read_verdict(str(node.result).strip())


def judge_runs(state) -> int:
    return sum(1 for n in state.execution_order if n.node_id == "judge")


def passed(state) -> bool:
    return verdict(state) == "pass"


def researched(state) -> bool:
    """Judge the research only if the researcher call worked; otherwise the graph stops there."""
    node = state.results.get("researcher")
    return node is not None and str(node.result).strip() != REMOTE_FAILURE


def failed(state) -> bool:
    """Loop back only while rounds remain: ADK's LoopAgent stops after max_iterations."""
    return verdict(state) == "fail" and judge_runs(state) < MAX_ROUNDS


def build_graph():
    b = GraphBuilder()
    b.add_node(remote("researcher", "http://localhost:8001/"), "researcher")
    b.add_node(remote("judge", "http://localhost:8002/"), "judge")
    b.add_node(remote("content_builder", "http://localhost:8003/"), "content_builder")
    b.add_edge("researcher", "judge", condition=researched)
    b.add_edge("judge", "researcher", condition=failed)
    b.add_edge("judge", "content_builder", condition=passed)
    b.add_edge("researcher", "content_builder", condition=passed)
    b.set_entry_point("researcher")
    b.set_max_node_executions(2 * MAX_ROUNDS + 1)
    b.reset_on_revisit(True)
    return b.build()


async def run(topic: str):
    """Run the graph; return each node execution as (node, seconds, reply text), from the stream events."""
    graph = build_graph()
    stages, started, result = [], {}, None
    async for ev in graph.stream_async(topic):
        kind = ev.get("type")
        if kind == "multiagent_node_start":
            started[ev["node_id"]] = time.time()
        elif kind == "multiagent_node_stop":
            text = str(ev["node_result"].result).strip()
            stages.append((ev["node_id"], time.time() - started.pop(ev["node_id"]), text))
        elif kind == "multiagent_result":
            result = ev["result"]
    return graph, result, stages


def main(topic: str) -> None:
    import asyncio

    t0 = time.time()
    _, result, stages = asyncio.run(run(topic))
    print(f"status={result.status} total_s={time.time() - t0:.1f} order={[n for n, _, _ in stages]}")
    round_ = 0
    for node, secs, text in stages:
        line = f"  {node:16s} {secs:6.1f} s"
        if node == "judge":
            round_ += 1
            line += f"  round={round_} verdict={read_verdict(text)} reply={text[:120]!r}"
        print(line)
    failed_nodes = [node for node, _, text in stages if text == REMOTE_FAILURE]
    if failed_nodes:
        print(f"FAILED on the remote side: {', '.join(failed_nodes)} (see that agent's log)")
        sys.exit(1)
    course = result.results.get("content_builder")
    text = str(course.result).strip() if course else ""
    print("\n" + (text or "(no course: the judge never passed the research)"))


if __name__ == "__main__":
    main(" ".join(sys.argv[1:]) or "Curling")
