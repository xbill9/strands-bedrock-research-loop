FROM srl-base
COPY agents /app/agents
COPY app /app/app
COPY tests /app/tests
WORKDIR /app/agents
