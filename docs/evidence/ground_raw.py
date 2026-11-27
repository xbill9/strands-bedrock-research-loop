import boto3, json, time
c = boto3.client("bedrock-runtime", region_name="us-east-1")
t = time.time()
r = c.converse(modelId="us.amazon.nova-2-lite-v1:0",
    messages=[{"role":"user","content":[{"text":"What did AWS announce about Nitro Sandboxes in November 2026? Two sentences."}]}],
    toolConfig={"tools":[{"systemTool":{"name":"nova_grounding"}}]})
print("secs", round(time.time()-t,1), "stop", r["stopReason"], "usage", r["usage"])
for b in r["output"]["message"]["content"]:
    print(list(b.keys()), json.dumps(b, default=str)[:400])
