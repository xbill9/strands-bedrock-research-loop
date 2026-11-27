# Notes

Newest first.

## 2026-11-27: on AgentCore Runtime and ECS Express Mode

The three agents run on AgentCore Runtime (code deploy, ARM64, Python 3.13, platform V2,
IAM inbound auth); the web app runs on ECS Express Mode and signs its A2A calls with SigV4.
One run through the public URL on "Curling": the judge failed round 1 and passed round 2,
then an 11,102-character course. One run from a laptop against the runtimes: 22.5 s
(researcher 6.9 s, judge 4.4 s, content builder 11.1 s), judge pass on round 1.

### AgentCore drops the A2A-Version header unless it is allowlisted

The first call through AgentCore failed with `A2A version '0.3' is not supported by this
handler. Expected version '1.0'.` a2a-sdk 1.x clients send `A2A-Version: 1.0`; AgentCore
passes only allowlisted request headers, and an a2a-sdk 1.x server treats a missing header
as 0.3. `--request-header-configuration '{"requestHeaderAllowlist": ["A2A-Version"]}'` fixes it.

### The agent card must advertise the runtime's URL

The a2a client sends its calls to the URL in the card. Each runtime is created, then updated
with `PUBLIC_URL` set to its own invocation URL, which needs the ARN from the create.

## 2026-11-27: web app and the fail path

The ADK frontend (`app/frontend`) runs unchanged. `app/main.py` runs the Strands graph in
process and turns its node start/stop events into the same NDJSON progress and result lines.
One run through it on "Curling": one `web_search` (5 sources, 3.6 s), judge pass on round 1,
an 11,520-character course.

The fail path, with `tests/fail_judge.py` (a judge that fails everything) on port 8012:

| Stage | Round 1 | Round 2 | Round 3 |
|---|---|---|---|
| researcher | 6.5 s | 13.8 s | 14.1 s |
| judge | 0.5 s | 0.5 s | 0.6 s |

36.1 s in total, `Status.COMPLETED`, no course. The researcher's queries followed the
feedback: `'Curling'` (5 sources), then `'curling rules detailed explanation'` twice
(4 sources, then 0).

### A graph execution limit is not a loop limit

With only `set_max_node_executions(7)`, the always-fail run started a fourth researcher round
and then ended `Status.FAILED` on the limit. The fail edge now also requires fewer than
`MAX_ROUNDS` judge runs, which stops cleanly after three rounds like ADK's `LoopAgent`.

### `execution_order` timings repeat on a loop

`result.execution_order` lists the same node object once per run, so `execution_time` shows
the last run's time on every row. The orchestrator times each run from the stream events.

## 2026-11-27: first end-to-end run, local Docker, us-east-1

Strands 1.66.0+pr3923, a2a-sdk 1.3.1, Nova 2 Lite (`us.amazon.nova-2-lite-v1:0`) for all three agents.

One run on "Curling": researcher 6.6 s, judge 1.2 s, content builder 7.0 s, 14.8 s in total.
The judge passed on the first round. The course: 6,688 characters, 7 `##` sections.
The ADK baseline in multi-agent-loop/NOTES.md (2026-11-25, Gemini, Cloud Shell) was 31 s.
One run each; different models, machines and clouds.

### Strands cannot use Bedrock server-side tools

Passing `nova_grounding` through `BedrockModel(additional_args={"toolConfig": ...})` fails.
The model ends its turn (`end_turn`), Strands sees the `toolUse` block, overrides the stop
reason to `tool_use` and looks for a local tool called `nova_grounding`
(`tool not found in registry`). The model searches three more times, then Strands sends the
history back with `citationsContent.content` and Bedrock rejects it:
`This model doesn't support the citationsContent.content field for assistant messages.`
The upstream PR for Bedrock system tools (harness-sdk#1318) was closed as stale on 2026-07-28.

The researcher calls Converse with `nova_grounding` inside an ordinary `@tool` instead.
A direct call returned a cited answer in 2.5 s.

### Nova 2 Lite's default output limit is too small for a course

Without `max_tokens`, the content builder raised `MaxTokensReachedException`. `MAX_TOKENS`
now defaults to 10000.

### A remote failure arrives as a successful reply

When the content builder failed, `A2AAgent` returned the text `Agent execution failed` as a
normal result and the graph reported `Status.COMPLETED`. The orchestrator checks for that text.

### The PR's agent card is not spec-complete

a2a-sdk 1.3.1 warns on every card: `REQUIRED fields missing or empty:
supported_interfaces[0].protocol_version, skills`.

