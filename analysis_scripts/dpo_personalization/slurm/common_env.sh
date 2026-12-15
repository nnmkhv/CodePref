#!/usr/bin/env bash
## Anna Mokhova
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
ROOT=.
if [[ ! -f .venv/bin/activate ]]; then echo 'Missing .venv: run bash setup_cluster.sh first.' >&2; exit 1; fi
source .venv/bin/activate
export TOKENIZERS_PARALLELISM=false
export PYTHONUNBUFFERED=1
# By default download the official Qwen release into HF cache. Override if the cluster
export MODEL_ID="${MODEL_ID:-Qwen/Qwen3-Coder-30B-A3B-Instruct}"
mkdir -p output/data output/logs

export HF_HOME="output/.hf_cache"
mkdir -p "$HF_HOME"
