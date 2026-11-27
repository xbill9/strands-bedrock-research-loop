import time
from strands import Agent
from strands.models.bedrock import BedrockModel
m = BedrockModel(model_id="us.amazon.nova-2-lite-v1:0", region_name="us-east-1",
    additional_args={"toolConfig": {"tools": [{"systemTool": {"name": "nova_grounding"}}]}})
a = Agent(model=m, callback_handler=None)
t = time.time()
r = a("What did AWS announce about Nitro Sandboxes in November 2026? Two sentences.")
print("secs", round(time.time()-t, 1), "stop", r.stop_reason)
print("TEXT:", str(r)[:600])
for msg in a.messages:
    print(msg["role"], [list(b.keys())[0] for b in msg["content"]])
