#!/usr/bin/env bash
# Deploy the researcher, judge and content builder to AgentCore Runtime as three
# A2A runtimes (code deploy, ARM64, IAM SigV4 inbound auth). Re-running updates them.
# Writes the runtime ARNs to build/runtimes.env.
# AgentCore drops request headers that are not allowlisted. a2a-sdk 1.x servers read
# the A2A-Version header and treat a missing one as 0.3, so it must be allowlisted.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REGION="${AWS_REGION:-us-east-1}"
ACCOUNT="$(aws sts get-caller-identity --query Account --output text)"
BUCKET="${CODE_BUCKET:-srl-agentcore-code-$ACCOUNT-$REGION}"
ROLE="${EXEC_ROLE:-srl-agentcore-exec}"
TAG="$(git -C "$ROOT" rev-parse --short HEAD)-$(date +%s)"
KEY="srl/agents-$TAG.zip"
MODEL_ID="${MODEL_ID:-us.amazon.nova-2-lite-v1:0}"
MODEL_BASE="${MODEL_ID#us.}"

echo "=== 1/4 code bucket and zip ==="
aws s3api head-bucket --bucket "$BUCKET" >/dev/null 2>&1 || {
  aws s3api create-bucket --bucket "$BUCKET" --region "$REGION" >/dev/null
  aws s3api put-public-access-block --bucket "$BUCKET" --public-access-block-configuration \
    BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true
}
aws s3 cp --only-show-errors "$ROOT/build/agents.zip" "s3://$BUCKET/$KEY"

echo "=== 2/4 execution role: Nova 2 Lite and logs only ==="
if ! aws iam get-role --role-name "$ROLE" >/dev/null 2>&1; then
  aws iam create-role --role-name "$ROLE" --assume-role-policy-document "{
    \"Version\": \"2012-10-17\",
    \"Statement\": [{\"Effect\": \"Allow\", \"Principal\": {\"Service\": \"bedrock-agentcore.amazonaws.com\"},
      \"Action\": \"sts:AssumeRole\", \"Condition\": {\"StringEquals\": {\"aws:SourceAccount\": \"$ACCOUNT\"}}}]}" >/dev/null
  sleep 10  # IAM propagation before AgentCore assumes the role
fi
aws iam put-role-policy --role-name "$ROLE" --policy-name srl-runtime --policy-document "{
  \"Version\": \"2012-10-17\",
  \"Statement\": [
    {\"Effect\": \"Allow\", \"Action\": [\"bedrock:InvokeModel\", \"bedrock:InvokeModelWithResponseStream\"],
     \"Resource\": [\"arn:aws:bedrock:*:$ACCOUNT:inference-profile/$MODEL_ID\",
                    \"arn:aws:bedrock:*::foundation-model/$MODEL_BASE\"]},
    {\"Effect\": \"Allow\", \"Action\": [\"logs:CreateLogGroup\", \"logs:CreateLogStream\", \"logs:PutLogEvents\", \"logs:DescribeLogStreams\"],
     \"Resource\": \"arn:aws:logs:$REGION:$ACCOUNT:log-group:/aws/bedrock-agentcore/runtimes/*\"}
  ]}"
ROLE_ARN="arn:aws:iam::$ACCOUNT:role/$ROLE"

runtime_id() {  # existing runtime id by name, or empty
  aws bedrock-agentcore-control list-agent-runtimes --region "$REGION" \
    --query "agentRuntimes[?agentRuntimeName=='$1'].agentRuntimeId | [0]" --output text | grep -v None || true
}

deploy() {  # name entrypoint public_url
  local name="$1" entry="$2" url="$3" id
  local artifact="{\"codeConfiguration\": {\"code\": {\"s3\": {\"bucket\": \"$BUCKET\", \"prefix\": \"$KEY\"}},
                   \"runtime\": \"PYTHON_3_13\", \"entryPoint\": [\"$entry\"]}}"
  local env="{\"ON_AGENTCORE\": \"1\", \"MODEL_ID\": \"$MODEL_ID\", \"PUBLIC_URL\": \"$url\"}"
  id="$(runtime_id "$name")"
  if [[ -z "$id" ]]; then
    aws bedrock-agentcore-control create-agent-runtime --region "$REGION" --agent-runtime-name "$name" \
      --agent-runtime-artifact "$artifact" --role-arn "$ROLE_ARN" \
      --network-configuration '{"networkMode": "PUBLIC"}' \
      --protocol-configuration '{"serverProtocol": "A2A"}' \
      --request-header-configuration '{"requestHeaderAllowlist": ["A2A-Version"]}' \
      --environment-variables "$env" --query agentRuntimeId --output text
  else
    aws bedrock-agentcore-control update-agent-runtime --region "$REGION" --agent-runtime-id "$id" \
      --agent-runtime-artifact "$artifact" --role-arn "$ROLE_ARN" \
      --network-configuration '{"networkMode": "PUBLIC"}' \
      --protocol-configuration '{"serverProtocol": "A2A"}' \
      --request-header-configuration '{"requestHeaderAllowlist": ["A2A-Version"]}' \
      --environment-variables "$env" --query agentRuntimeId --output text
  fi
}

wait_ready() {  # runtime id: poll until READY; print the failure and stop on *FAILED
  local id="$1" s
  for i in $(seq 90); do
    s="$(aws bedrock-agentcore-control get-agent-runtime --region "$REGION" --agent-runtime-id "$id" --query status --output text)"
    [[ "$s" == READY ]] && { echo "$id READY" >&2; return 0; }
    if [[ "$s" == *FAILED* ]]; then
      echo "$id $s: $(aws bedrock-agentcore-control get-agent-runtime --region "$REGION" --agent-runtime-id "$id" --query failureReason --output text)" >&2
      exit 1
    fi
    sleep 5
  done
  echo "$id still $s" >&2; exit 1
}

invoke_url() {  # runtime ARN -> its A2A invocation URL
  python3 -c "import sys,urllib.parse as u; print('https://bedrock-agentcore.$REGION.amazonaws.com/runtimes/'+u.quote(sys.argv[1],safe='')+'/invocations/')" "$1"
}

echo "=== 3/4 runtimes ==="
: > "$ROOT/build/runtimes.env.tmp"
for spec in researcher:researcher.py judge:judge.py content_builder:content_builder.py; do
  agent="${spec%%:*}"; entry="${spec#*:}"; name="srl_$agent"
  id="$(runtime_id "$name")"
  [[ -z "$id" ]] && id="$(deploy "$name" "$entry" "pending")"  # the card URL needs the ARN: create, then set it
  wait_ready "$id"
  arn="arn:aws:bedrock-agentcore:$REGION:$ACCOUNT:runtime/$id"
  deploy "$name" "$entry" "$(invoke_url "$arn")" >/dev/null
  echo "${agent^^}_ARN=$arn" | tee -a "$ROOT/build/runtimes.env.tmp"
done
mv "$ROOT/build/runtimes.env.tmp" "$ROOT/build/runtimes.env"

echo "=== 4/4 wait for READY ==="
for id in $(sed 's#.*/##' "$ROOT/build/runtimes.env"); do wait_ready "$id"; done
