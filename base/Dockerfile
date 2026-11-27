# Strands with the unmerged A2A 1.x migration (strands-agents/harness-sdk PR #3923)
FROM python:3.14-slim
RUN apt-get update && apt-get install -y --no-install-recommends git && rm -rf /var/lib/apt/lists/*
ARG STRANDS_SHA=95477761ec3837f68ddf540bf5e766cf431fcaf1
ENV SETUPTOOLS_SCM_PRETEND_VERSION_FOR_STRANDS_AGENTS=1.66.0+pr3923 \
    SETUPTOOLS_SCM_PRETEND_VERSION=1.66.0+pr3923 \
    PYTHONUNBUFFERED=1
RUN pip install --no-cache-dir \
      "strands-agents[a2a] @ git+https://github.com/waitasecant/harness-sdk@${STRANDS_SHA}#subdirectory=strands-py" \
      "a2a-sdk[http-server]>=1.3.1,<2" uvicorn fastapi boto3
