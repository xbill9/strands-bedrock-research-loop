# Strands + Bedrock port of the ADK research -> judge -> course loop.
.PHONY: all help lint local down test deploy url destroy clean

all: help

help:
	@echo "make lint      ruff lint and format check (offline)"
	@echo "make local     run everything in Docker; UI at http://localhost:8000"
	@echo "make down      stop the local containers"
	@echo "make test      fail-path check: a judge that always fails, loop stops after 3 rounds (calls Bedrock)"
	@echo "make deploy    agents to AgentCore, UI to ECS Express Mode; prints the public URL"
	@echo "make url       print the public URL"
	@echo "make destroy   delete everything make deploy created"
	@echo "make clean     remove build output and caches"

lint:
	ruff check .
	ruff format --check .
	@echo "lint OK"

# Containers get your current short-lived AWS session; rerun `make local` when it expires.
local:
	aws configure export-credentials --format env-no-export > .aws.env && chmod 600 .aws.env
	docker build -q -t srl-base base
	docker build -q -t srl-agents .
	docker compose up -d --force-recreate
	@echo "UI: http://localhost:8000"

down:
	docker compose --profile test down
	rm -f .aws.env

test: local
	docker compose --profile test up -d stub_judge
	docker compose run --rm -e RESEARCHER_URL=http://researcher:8001/ -e JUDGE_URL=http://stub_judge:8012/ \
	  -e CONTENT_BUILDER_URL=http://content_builder:8003/ researcher python orchestrator.py Curling

deploy:
	infra/build_zip.sh
	infra/deploy_agents.sh
	infra/deploy_ui.sh

url:
	@aws ecs describe-express-gateway-service --region us-east-1 \
	  --service-arn arn:aws:ecs:us-east-1:$$(aws sts get-caller-identity --query Account --output text):service/default/srl-web \
	  --query "service.activeConfigurations[0].ingressPaths[0].endpoint" --output text

destroy:
	infra/destroy.sh

clean:
	rm -rf build agents/__pycache__ app/__pycache__ .ruff_cache
