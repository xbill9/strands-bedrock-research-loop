# Notes

Newest first.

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

### Not tested yet

- The fail path: the judge has passed on the first round every time, so the loop back to the
  researcher has not run.
- Whether the researcher called `web_search` in the end-to-end run (its output is not logged).
