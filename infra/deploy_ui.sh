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
BUILD_PROJECT="${BUILD_PROJECT:-srl-web-build}"
BUILD_ROLE="${BUILD_ROLE:-srl-web-build}"
TAG="$(git -C "$ROOT" rev-parse --short HEAD)-$(date +%s)"
source "$ROOT/build/runtimes.env"

echo "=== 1/4 ECR repository and image, built in CodeBuild ==="
aws ecr describe-repositories --repository-names "$ECR_REPO" --region "$REGION" >/dev/null 2>&1 ||
  aws ecr create-repository --repository-name "$ECR_REPO" --region "$REGION" \
    --image-scanning-configuration scanOnPush=true >/dev/null
REGISTRY="$ACCOUNT.dkr.ecr.$REGION.amazonaws.com"
IMAGE="$REGISTRY/$ECR_REPO:$TAG"

# The source goes to the agents' code bucket (deploy_agents.sh creates it); CodeBuild builds and pushes from there.
BUCKET="${CODE_BUCKET:-srl-agentcore-code-$ACCOUNT-$REGION}"
SRC_KEY=ui/source.zip
mkdir -p "$ROOT/build"
rm -f "$ROOT/build/ui-source.zip"
(cd "$ROOT" && git ls-files -co --exclude-standard Dockerfile requirements.txt agents app |
  zip -q "$ROOT/build/ui-source.zip" -@)
aws s3 cp --only-show-errors "$ROOT/build/ui-source.zip" "s3://$BUCKET/$SRC_KEY"

if ! aws iam get-role --role-name "$BUILD_ROLE" >/dev/null 2>&1; then
  aws iam create-role --role-name "$BUILD_ROLE" --assume-role-policy-document '{
    "Version": "2012-10-17",
    "Statement": [{"Effect": "Allow", "Principal": {"Service": "codebuild.amazonaws.com"},
                   "Action": "sts:AssumeRole"}]}' >/dev/null
fi
aws iam put-role-policy --role-name "$BUILD_ROLE" --policy-name srl-web-build --policy-document "{
  \"Version\": \"2012-10-17\",
  \"Statement\": [
    {\"Effect\": \"Allow\", \"Action\": [\"logs:CreateLogGroup\", \"logs:CreateLogStream\", \"logs:PutLogEvents\"],
     \"Resource\": \"arn:aws:logs:$REGION:$ACCOUNT:log-group:/aws/codebuild/$BUILD_PROJECT*\"},
    {\"Effect\": \"Allow\", \"Action\": [\"s3:GetObject\", \"s3:GetObjectVersion\"],
     \"Resource\": \"arn:aws:s3:::$BUCKET/$SRC_KEY\"},
    {\"Effect\": \"Allow\", \"Action\": \"ecr:GetAuthorizationToken\", \"Resource\": \"*\"},
    {\"Effect\": \"Allow\",
     \"Action\": [\"ecr:BatchCheckLayerAvailability\", \"ecr:InitiateLayerUpload\", \"ecr:UploadLayerPart\",
                \"ecr:CompleteLayerUpload\", \"ecr:PutImage\", \"ecr:BatchGetImage\"],
     \"Resource\": \"arn:aws:ecr:$REGION:$ACCOUNT:repository/$ECR_REPO\"}]}"

BUILDSPEC='version: 0.2
phases:
  pre_build:
    commands:
      - aws ecr get-login-password --region $AWS_REGION | docker login --username AWS --password-stdin ${IMAGE%%/*}
  build:
    commands:
      - docker build -t $IMAGE .
      - docker push $IMAGE'
if ! aws codebuild batch-get-projects --names "$BUILD_PROJECT" --region "$REGION" \
    --query 'projects[0].name' --output text 2>/dev/null | grep -qx "$BUILD_PROJECT"; then
  # A new role takes a few seconds before CodeBuild may assume it.
  for attempt in 1 2 3 4 5 6; do
    aws codebuild create-project --region "$REGION" --name "$BUILD_PROJECT" \
      --source "{\"type\": \"S3\", \"location\": \"$BUCKET/$SRC_KEY\", \"buildspec\": $(jq -Rs . <<< "$BUILDSPEC")}" \
      --artifacts type=NO_ARTIFACTS \
      --environment type=LINUX_CONTAINER,image=aws/codebuild/standard:7.0,computeType=BUILD_GENERAL1_SMALL,privilegedMode=true \
      --service-role "arn:aws:iam::$ACCOUNT:role/$BUILD_ROLE" >/dev/null && break
    [ "$attempt" = 6 ] && exit 1
    sleep 10
  done
fi
BUILD_ID=$(aws codebuild start-build --region "$REGION" --project-name "$BUILD_PROJECT" \
  --environment-variables-override "name=IMAGE,value=$IMAGE" --query build.id --output text)
echo "build $BUILD_ID"
while :; do
  STATUS=$(aws codebuild batch-get-builds --region "$REGION" --ids "$BUILD_ID" --query 'builds[0].buildStatus' --output text)
  [ "$STATUS" != IN_PROGRESS ] && break
  sleep 10
done
if [ "$STATUS" != SUCCEEDED ]; then
  echo "image build $STATUS; logs: aws logs tail /aws/codebuild/$BUILD_PROJECT --region $REGION" >&2
  exit 1
fi
echo "image $IMAGE"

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
