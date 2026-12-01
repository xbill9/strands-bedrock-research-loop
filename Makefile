# Strands + Bedrock port of the ADK research -> judge -> course loop.
.PHONY: all help install lint local down test deploy url destroy clean

all: help

help:
	@echo "make install   install the packages into the active python3"
	@echo "make lint      ruff lint and format check (offline)"
	@echo "make local     agents and UI on this machine; UI at http://localhost:8000"
	@echo "make down      stop the local processes"
	@echo "make test      fail-path check: a judge that always fails, loop stops after 3 rounds (calls Bedrock)"
	@echo "make deploy    agents to AgentCore, UI to ECS Express Mode (image built in CodeBuild); prints the public URL"
	@echo "make url       print the public URL"
	@echo "make destroy   delete everything make deploy created"
	@echo "make clean     remove build output, logs and caches"

# Strands with A2A 1.x (strands-agents/harness-sdk PR #3923), built from a git commit. The version stamp keeps pip
# from reading it as 0.1.dev; --no-deps because requirements.txt carries its requirements (see the note there).
STRANDS := strands-agents @ git+https://github.com/waitasecant/harness-sdk@95477761ec3837f68ddf540bf5e766cf431fcaf1\#subdirectory=strands-py

install:
	python3 -m pip install -r requirements.txt
	SETUPTOOLS_SCM_PRETEND_VERSION=1.66.0+pr3923 python3 -m pip install --no-deps "$(STRANDS)"

lint:
	ruff check .
	ruff format --check .
	@echo "lint OK"

local:
	infra/local.sh up

down:
	infra/local.sh down

test:
	infra/local.sh up stub
	cd agents && JUDGE_URL=http://localhost:8012/ python3 orchestrator.py Curling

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
	rm -rf build .run agents/__pycache__ app/__pycache__ tests/__pycache__ .ruff_cache
