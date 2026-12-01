# The web app's image for ECS. infra/deploy_ui.sh builds it in AWS CodeBuild; nothing builds it locally.
FROM public.ecr.aws/docker/library/python:3.14-slim
RUN apt-get update && apt-get install -y --no-install-recommends git && rm -rf /var/lib/apt/lists/*
ENV PYTHONUNBUFFERED=1 SETUPTOOLS_SCM_PRETEND_VERSION=1.66.0+pr3923
COPY requirements.txt /app/requirements.txt
RUN pip install --no-cache-dir -r /app/requirements.txt && pip install --no-cache-dir --no-deps \
      "strands-agents @ git+https://github.com/waitasecant/harness-sdk@95477761ec3837f68ddf540bf5e766cf431fcaf1#subdirectory=strands-py"
COPY agents /app/agents
COPY app /app/app
WORKDIR /app/agents
