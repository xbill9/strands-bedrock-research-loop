#!/usr/bin/env bash
# Delete everything deploy created: the ECS Express service, the three AgentCore
# runtimes, the ECR repo, the CodeBuild project, the code bucket and the three IAM roles.
set -uo pipefail
REGION="${AWS_REGION:-us-east-1}"
ACCOUNT="$(aws sts get-caller-identity --query Account --output text)"

aws ecs delete-express-gateway-service --region "$REGION" \
  --service-arn "arn:aws:ecs:$REGION:$ACCOUNT:service/default/srl-web" >/dev/null && echo "deleted ECS service srl-web"
for id in $(aws bedrock-agentcore-control list-agent-runtimes --region "$REGION" \
    --query "agentRuntimes[?starts_with(agentRuntimeName,'srl_')].agentRuntimeId" --output text); do
  aws bedrock-agentcore-control delete-agent-runtime --region "$REGION" --agent-runtime-id "$id" >/dev/null && echo "deleted runtime $id"
done
aws codebuild delete-project --region "$REGION" --name srl-web-build >/dev/null && echo "deleted CodeBuild project srl-web-build"
aws ecr delete-repository --region "$REGION" --repository-name srl-web --force >/dev/null && echo "deleted ECR repo srl-web"
aws s3 rb --force "s3://srl-agentcore-code-$ACCOUNT-$REGION" >/dev/null && echo "deleted code bucket"
aws iam delete-role-policy --role-name srl-web-task --policy-name invoke-srl-runtimes &&
  aws iam delete-role --role-name srl-web-task && echo "deleted role srl-web-task"
aws iam delete-role-policy --role-name srl-web-build --policy-name srl-web-build &&
  aws iam delete-role --role-name srl-web-build && echo "deleted role srl-web-build"
aws iam delete-role-policy --role-name srl-agentcore-exec --policy-name srl-runtime &&
  aws iam delete-role --role-name srl-agentcore-exec && echo "deleted role srl-agentcore-exec"
