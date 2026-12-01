#!/usr/bin/env bash
# Run the three agents and the web app on this machine, on the active python3, with your `aws login`.
#   infra/local.sh up [stub]   start everything (stub: also the always-fail judge on 8012)
#   infra/local.sh down        stop it
# Logs and pids go to .run/.
set -euo pipefail
cd "$(dirname "$0")/.."
RUN=.run
mkdir -p "$RUN"
export AWS_REGION=${AWS_REGION:-us-east-1}

start() {  # name, dir, command...
  local name=$1 dir=$2; shift 2
  (cd "$dir" && exec "$@") > "$RUN/$name.log" 2>&1 &
  echo $! > "$RUN/$name.pid"
}

wait_http() {  # url, seconds
  for _ in $(seq "$2"); do curl -sf -o /dev/null "$1" && return 0; sleep 1; done
  echo "timed out waiting for $1 (logs in $RUN/)" >&2; return 1
}

down() {  # stop and wait, so a restart can take the ports
  local pids=()
  for f in "$RUN"/*.pid; do
    [ -e "$f" ] && { pids+=("$(cat "$f")"); rm -f "$f"; }
  done
  [ ${#pids[@]} -gt 0 ] && kill "${pids[@]}" 2>/dev/null || true
  for p in "${pids[@]}"; do while kill -0 "$p" 2>/dev/null; do sleep 0.2; done; done
}

up() {
  down
  start researcher agents python3 researcher.py
  start judge agents python3 judge.py
  start content_builder agents python3 content_builder.py
  if [ "${1:-}" = stub ]; then
    start stub_judge agents python3 ../tests/fail_judge.py
    wait_http http://localhost:8012/ping 60
  fi
  for p in 8001 8002 8003; do wait_http "http://localhost:$p/ping" 60; done
  start web app python3 main.py
  wait_http http://localhost:8000/healthz 60
  echo "UI: http://localhost:8000"
}

"${1:-up}" "${@:2}"
