# strands-bedrock-research-loop

A straight port of the ADK research → judge → course pipeline in
[multi-agent-loop](https://github.com/xbill9/multi-agent-loop) (`codelab-complete`) to
Strands Agents on Amazon Bedrock. Same prompts, same `JudgeFeedback` schema, same
three-round limit; each agent is its own A2A 1.x service.

| ADK | Strands / Bedrock |
|---|---|
| `SequentialAgent(LoopAgent(researcher, judge, EscalationChecker), content_builder)` | One `GraphBuilder` graph: `judge --fail--> researcher`, `judge --pass--> content_builder`, `set_max_node_executions(7)` |
| `output_schema=JudgeFeedback` | `structured_output_model=JudgeFeedback` (same Pydantic class) |
| `google_search` | Amazon Nova Web Grounding (`nova_grounding`) inside a `@tool` |
| `RemoteA2aAgent` | `A2AAgent` |
| `gemini-3-flash-preview` | `us.amazon.nova-2-lite-v1:0` |

## Strands version

Released Strands (1.67.0) pins `a2a-sdk<0.4`. This repo builds Strands from the
unmerged A2A 1.x migration, [strands-agents/harness-sdk#3923](https://github.com/strands-agents/harness-sdk/pull/3923),
commit `95477761`, with `a2a-sdk` 1.3.1. See `base/Dockerfile`.

## Run

```bash
docker build -t srl-base base && docker build -t srl-agents .
aws configure export-credentials --format env-no-export > .aws.env   # short-lived; git-ignored
docker compose up -d
docker compose run --rm -e RESEARCHER_URL=http://researcher:8001/ -e JUDGE_URL=http://judge:8002/ \
  -e CONTENT_BUILDER_URL=http://content_builder:8003/ researcher python orchestrator.py Curling
```

## Notes

See [NOTES.md](NOTES.md).
