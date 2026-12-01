# strands-bedrock-research-loop

The ADK course creator from [multi-agent-loop](https://github.com/xbill9/multi-agent-loop),
ported to Strands Agents on Amazon Bedrock. A researcher searches the web, a judge passes or
fails the research (up to three rounds), and a content builder writes the course.

## Use it

```bash
make install   # packages into your python3
make local     # run it on your machine: http://localhost:8000
make deploy    # put it on AWS and print the public URL
make destroy   # remove it from AWS
```

`make help` lists the rest. Needs `python3` and a signed-in AWS CLI (`aws login`, us-east-1). No Docker:
`make local` runs four processes on the host, and `make deploy` builds the web app's image in AWS CodeBuild.

## What runs where

- **Agents:** researcher, judge, content builder, each on Amazon Bedrock AgentCore Runtime,
  using Amazon Nova 2 Lite. The researcher searches with Nova Web Grounding.
- **Web app:** the original ADK frontend on ECS Express Mode. It runs the loop and calls
  the agents over A2A, signed with IAM.

## Strands version

Released Strands (1.67.0) only supports `a2a-sdk` 0.3. This repo uses the unmerged
A2A 1.x migration, [strands-agents/harness-sdk#3923](https://github.com/strands-agents/harness-sdk/pull/3923),
pinned to commit `95477761`. Findings are in [NOTES.md](NOTES.md).
