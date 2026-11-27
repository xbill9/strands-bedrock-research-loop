#!/usr/bin/env bash
# Run the web app (ADK frontend + Strands graph) on ECS Express Mode, pointed at the
# three AgentCore runtimes in build/runtimes.env. Public, no sign-in: a demo.
# Re-running updates the service in place.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REGION="${AWS_REGION:-us-east-1}"
ACCOUNT="$(aws sts get-caller-identity --query Account --output text)"
SERVICE="${UI_SERVICE:-srl-web}"
ECR_REPO="${ECR_REPO:-srl-web}"
TASK_ROLE="${UI_TASK_ROLE:-srl-web-task}"
TAG="$(git -C "$ROOT" rev-parse --short HEAD)-$(date +%s)"
source "$ROOT/build/runtimes.env"

echo "=== 1/4 ECR repository and image ==="
aws ecr describe-repositories --repository-names "$ECR_REPO" --region "$REGION" >/dev/null 2>&1 ||
  aws ecr create-repository --repository-name "$ECR_REPO" --region "$REGION" \
    --image-scanning-configuration scanOnPush=true >/dev/null
REGISTRY="$ACCOUNT.dkr.ecr.$REGION.amazonaws.com"
IMAGE="$REGISTRY/$ECR_REPO:$TAG"
aws ecr get-login-password --region "$REGION" | docker login --username AWS --password-stdin "$REGISTRY" >/dev/null
docker build -q -t srl-agents "$ROOT" >/dev/null
docker tag srl-agents "$IMAGE" && docker push -q "$IMAGE" >/dev/null

echo "=== 2/4 task role: may invoke these three runtimes, nothing else ==="
if ! aws iam get-role --role-name "$TASK_ROLE" >/dev/null 2>&1; then
  aws iam create-role --role-name "$TASK_ROLE" --assume-role-policy-document '{
    "Version": "2012-10-17",
    "Statement": [{"Effect": "Allow", "Principal": {"Service": "ecs-tasks.amazonaws.com"},
                   "Action": "sts:AssumeRole"}]}' >/dev/null
fi
RES="\"$RESEARCHER_ARN\", \"$RESEARCHER_ARN/*\", \"$JUDGE_ARN\", \"$JUDGE_ARN/*\", \"$CONTENT_BUILDER_ARN\", \"$CONTENT_BUILDER_ARN/*\""
aws iam put-role-policy --role-name "$TASK_ROLE" --policy-name invoke-srl-runtimes --policy-document "{
  \"Version\": \"2012-10-17\",
  \"Statement\": [{\"Effect\": \"Allow\",
                   \"Action\": [\"bedrock-agentcore:InvokeAgentRuntime\", \"bedrock-agentcore:GetAgentCard\"],
                   \"Resource\": [$RES]}]}"

echo "=== 3/4 ECS Express Mode service ==="
CONTAINER="{
  \"image\": \"$IMAGE\",
  \"containerPort\": 8000,
  \"command\": [\"python\", \"/app/app/main.py\"],
  \"environment\": [
    {\"name\": \"RESEARCHER_ARN\", \"value\": \"$RESEARCHER_ARN\"},
    {\"name\": \"JUDGE_ARN\", \"value\": \"$JUDGE_ARN\"},
    {\"name\": \"CONTENT_BUILDER_ARN\", \"value\": \"$CONTENT_BUILDER_ARN\"},
    {\"name\": \"AWS_REGION\", \"value\": \"$REGION\"}
  ]
}"
SVC_ARN="arn:aws:ecs:$REGION:$ACCOUNT:service/default/$SERVICE"
EXISTING="$(aws ecs describe-express-gateway-service --service-arn "$SVC_ARN" --region "$REGION" \
  --query 'service.status.statusCode' --output text 2>/dev/null || true)"
if [[ "$EXISTING" == "ACTIVE" ]]; then
  aws ecs update-express-gateway-service --region "$REGION" --service-arn "$SVC_ARN" \
    --primary-container "$CONTAINER" >/dev/null
else
  aws ecs create-express-gateway-service --region "$REGION" \
    --service-name "$SERVICE" \
    --execution-role-arn "arn:aws:iam::$ACCOUNT:role/ecsTaskExecutionRole" \
    --infrastructure-role-arn "arn:aws:iam::$ACCOUNT:role/ecsInfrastructureRoleForExpressServices" \
    --task-role-arn "arn:aws:iam::$ACCOUNT:role/$TASK_ROLE" \
    --health-check-path /healthz \
    --cpu 1024 --memory 2048 \
    --scaling-target '{"minTaskCount": 1, "maxTaskCount": 1}' \
    --primary-container "$CONTAINER" >/dev/null
fi

echo "=== 4/4 endpoint ==="
aws ecs describe-express-gateway-service --region "$REGION" --service-arn "$SVC_ARN" \
  --query 'service.activeConfigurations[0].ingressPaths[0].endpoint' --output text
