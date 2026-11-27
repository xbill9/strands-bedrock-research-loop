"""Toggle the researcher runtime's request header allowlist and report the runtime's settings.

    python3 header_allowlist_check.py <runtime-id> off|on
"""
import sys
import time

import boto3

rid, mode = sys.argv[1], sys.argv[2]
c = boto3.client("bedrock-agentcore-control", region_name="us-east-1")
r = c.get_agent_runtime(agentRuntimeId=rid)
args = dict(agentRuntimeId=rid, agentRuntimeArtifact=r["agentRuntimeArtifact"], roleArn=r["roleArn"],
            networkConfiguration=r["networkConfiguration"], protocolConfiguration=r["protocolConfiguration"],
            environmentVariables=r["environmentVariables"])
if mode == "on":
    args["requestHeaderConfiguration"] = {"requestHeaderAllowlist": ["A2A-Version"]}
c.update_agent_runtime(**args)
while (s := c.get_agent_runtime(agentRuntimeId=rid))["status"] not in ("READY", "UPDATE_FAILED"):
    time.sleep(5)
print(rid, s["status"], "allowlist:", s.get("requestHeaderConfiguration", {}).get("requestHeaderAllowlist"))
