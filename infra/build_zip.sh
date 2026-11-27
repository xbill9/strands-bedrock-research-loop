#!/usr/bin/env bash
# Package the agents for AgentCore Runtime (code deploy, ARM64, Python 3.13):
# one zip with every agent module and its dependencies at the zip root.
# Strands comes from harness-sdk PR #3923 at a pinned commit, built as a wheel.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/build"
STRANDS_SHA="${STRANDS_SHA:-95477761ec3837f68ddf540bf5e766cf431fcaf1}"
SRC="${STRANDS_SRC:-$OUT/harness-sdk}"
rm -rf "$OUT/staging" "$OUT/wheels" "$OUT/agents.zip"; mkdir -p "$OUT/staging" "$OUT/wheels"

if [[ ! -d "$SRC/.git" ]]; then
  git init -q "$SRC" && git -C "$SRC" remote add origin https://github.com/waitasecant/harness-sdk.git
fi
git -C "$SRC" fetch -q --depth 1 origin "$STRANDS_SHA" && git -C "$SRC" checkout -q "$STRANDS_SHA"
SETUPTOOLS_SCM_PRETEND_VERSION=1.66.0+pr3923 python3 -m pip wheel -q --no-deps -w "$OUT/wheels" "$SRC/strands-py"

python3 -m pip install -q --target "$OUT/staging" \
  --platform manylinux2014_aarch64 --platform manylinux_2_28_aarch64 \
  --implementation cp --python-version 3.13 --only-binary=:all: \
  "$OUT"/wheels/strands_agents-*.whl "a2a-sdk[http-server]>=1.3.1,<2" uvicorn fastapi boto3
cp "$ROOT"/agents/*.py "$OUT/staging/"
find "$OUT/staging" -name __pycache__ -prune -exec rm -rf {} +
python3 -c "import shutil,sys; shutil.make_archive(sys.argv[1], \"zip\", sys.argv[2])" "$OUT/agents" "$OUT/staging"
ls -la "$OUT/agents.zip"
