#!/usr/bin/env bash
## Anna Mokhova
set -euo pipefail
cd "$(dirname "$0")/.."
HERE=followup_eval
RESULTS="output/followup_eval/humaneval"
styles=(pragmatic efficient)
[[ ! -s "$RESULTS/base.jsonl" ]] || styles+=(base)
for style in "${styles[@]}"; do test -s "$RESULTS/$style.jsonl" || { echo "Missing $RESULTS/$style.jsonl" >&2; exit 1; }; done
command -v docker >/dev/null || { echo 'Docker is not installed. Use Windows Docker Desktop instead.' >&2; exit 1; }
docker build -t codepref-evalplus:0.3.1 -f "$HERE/Dockerfile.evalplus" "$HERE"
for style in "${styles[@]}"; do
  docker run --rm --network none --read-only --cap-drop ALL --security-opt no-new-privileges \
    --pids-limit 256 --cpus 6 --memory 16g --shm-size 512m \
    --user "$(id -u):$(id -g)" \
    --tmpfs /tmp:rw,exec,nosuid,size=2g \
    --mount "type=bind,source=$(pwd)/$RESULTS,target=/results" \
    codepref-evalplus:0.3.1 \
    python -m evalplus.evaluate --dataset humaneval --samples "/results/$style.jsonl" --parallel 4
done
python3 followup_eval/scripts/summarize_eval.py
