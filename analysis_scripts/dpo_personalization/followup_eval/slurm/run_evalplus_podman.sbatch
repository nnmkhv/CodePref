#!/usr/bin/env bash
## Anna Mokhova
#SBATCH --job-name=cp_evalplus
#SBATCH --partition=cpu
#SBATCH --qos=cpu
#SBATCH --cpus-per-task=6
#SBATCH --mem=32G
#SBATCH --time=03:00:00
#SBATCH --output=output/logs/followup_eval/%x-%j.out
#SBATCH --error=output/logs/followup_eval/%x-%j.err
set -euo pipefail

ROOT=.
source .venv/bin/activate
RESULTS="$ROOT/output/followup_eval/humaneval"
styles=(pragmatic efficient)
[[ ! -s "$RESULTS/base.jsonl" ]] || styles+=(base)
SCRIPT=followup_eval/scripts/summarize_eval.py
CONTAINERFILE="$ROOT/followup_eval/Containerfile.podman_evalplus"
MODE="${CODEPREF_BUILD_ONLY:-0}"

if [[ "$MODE" != 1 && "${EVALPLUS_SANDBOX_APPROVED:-}" != YES ]]; then
  echo 'REFUSED: User must confirm that UKP permits executing model-generated code in this Podman/SLURM configuration.' >&2
  echo 'After approval, submit with: sbatch --export=ALL,EVALPLUS_SANDBOX_APPROVED=YES followup_eval/slurm/run_evalplus_podman.sbatch' >&2
  exit 2
fi

python3 - "$RESULTS" <<'PY'
import json, pathlib, sys
r=pathlib.Path(sys.argv[1]); expected={f'HumanEval/{i}' for i in range(164)}
for style in ('pragmatic','efficient') + (('base',) if (r / 'base.jsonl').exists() else ()):
    p=r/f'{style}.jsonl'
    if not p.is_file(): raise SystemExit(f'Missing {p}')
    rows=[json.loads(line) for line in p.read_text(encoding='utf-8').splitlines() if line.strip()]
    ids=[row.get('task_id') for row in rows]
    if len(rows)!=164 or set(ids)!=expected or len(ids)!=len(set(ids)):
        raise SystemExit(f'{p}: incomplete or duplicate task IDs')
    if any(not isinstance(row.get('solution'),str) or not row['solution'].strip() for row in rows):
        raise SystemExit(f'{p}: missing complete-function solution')
    print(style, '164 complete-function solutions: OK')
PY

BASE=$(mktemp -d "${TMPDIR:-/tmp}/cp-evalplus-${SLURM_JOB_ID}-XXXXXX")
trap 'rm -rf -- "$BASE"' EXIT
export XDG_RUNTIME_DIR="$BASE/runtime"
mkdir -p "$XDG_RUNTIME_DIR"
chmod 700 "$XDG_RUNTIME_DIR"
PODMAN=(
  podman
  --root="$BASE/storage"
  --runroot="$BASE/run"
  --storage-driver=vfs
  --storage-opt=vfs.ignore_chown_errors=true
  --cgroup-manager=cgroupfs
  --events-backend=file
)
IMAGE=localhost/codepref-evalplus:0.3.1

echo "Node: $(hostname) Job: ${SLURM_JOB_ID} Mode: ${MODE}"
echo "Container image build (network required for image and benchmark download)"
"${PODMAN[@]}" build --tag "$IMAGE" --file "$CONTAINERFILE" "$ROOT/followup_eval"
echo "Image details:"
"${PODMAN[@]}" image inspect "$IMAGE" --format '{{.Id}}'

if [[ "$MODE" == 1 ]]; then
  echo 'BUILD-ONLY TEST SUCCESSFUL; no generated solutions executed'
  exit 0
fi

for style in "${styles[@]}"; do
  WORK="$BASE/$style"
  mkdir -p "$WORK"
  chmod 700 "$WORK"
  cp "$RESULTS/$style.jsonl" "$WORK/$style.jsonl"
  sha256sum "$RESULTS/$style.jsonl"
  echo "EvalPlus HumanEval + HumanEval+: $style"
  "${PODMAN[@]}" run --rm --pull=never \
    --userns=host --cgroupns=host \
    --network=none --read-only \
    --cap-drop=ALL --security-opt=no-new-privileges \
    --pids-limit=256 \
    --tmpfs /tmp:rw,exec,nosuid,nodev,size=2g \
    --volume "$WORK:/work:rw,Z" \
    -e HF_HUB_OFFLINE=1 -e HF_DATASETS_OFFLINE=1 \
    "$IMAGE" \
    python -m evalplus.evaluate --dataset humaneval \
       --samples "/work/$style.jsonl" --parallel 4

  if [[ -s "$WORK/$style.eval_results.json" ]]; then
    SRC="$WORK/$style.eval_results.json"
  elif [[ -s "$WORK/${style}_eval_results.json" ]]; then
    SRC="$WORK/${style}_eval_results.json"
  else
    echo "EvalPlus did not create a result JSON for $style" >&2
    ls -la "$WORK" >&2
    exit 3
  fi
  cp "$SRC" "$RESULTS/${style}_eval_results.json"
  echo "Saved $RESULTS/${style}_eval_results.json"
done

python "$SCRIPT"
echo 'EVALPLUS COMPLETED SUCCESSFULLY'
