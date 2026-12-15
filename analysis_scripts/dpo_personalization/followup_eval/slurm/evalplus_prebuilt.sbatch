#!/usr/bin/env bash
## Anna Mokhova
#SBATCH --job-name=cp_eval_prebuilt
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
MODE="${CODEPREF_EVAL_MODE:-preflight}"
IMAGE='docker.io/ganler/evalplus@sha256:26b118098bef281fe8dfe999bf05f1d5b45374b4e6c00161ec0f30592aef4740'

if [[ "$MODE" != preflight && "$MODE" != evaluate ]]; then
  echo "Unexpected CODEPREF_EVAL_MODE: $MODE" >&2; exit 2
fi
if [[ "$MODE" == evaluate && "${EVALPLUS_SANDBOX_APPROVED:-}" != YES ]]; then
  echo 'REFUSED: confirm UKP IT approval for this untrusted-code sandbox before running evaluation.' >&2
  exit 2
fi

python3 - "$RESULTS" <<'PY'
import json, pathlib, sys
root = pathlib.Path(sys.argv[1]); required = {f'HumanEval/{i}' for i in range(164)}
for name in ('pragmatic', 'efficient') + (('base',) if (root / 'base.jsonl').exists() else ()):
    fp = root / f'{name}.jsonl'
    rows = [json.loads(s) for s in fp.read_text(encoding='utf-8').splitlines() if s.strip()]
    ids = [r.get('task_id') for r in rows]
    assert len(ids) == 164 and len(set(ids)) == 164 and set(ids) == required, (name, len(ids))
    assert all(isinstance(r.get('solution'), str) and r['solution'].strip() for r in rows)
    print(f'{name}: 164 complete-function solutions verified', flush=True)
PY

BASE=$(mktemp -d "${TMPDIR:-/tmp}/cp-evalprebuilt-${SLURM_JOB_ID}-XXXXXX")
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

printf 'Node: %s; Job: %s; Mode: %s\n' "$(hostname)" "$SLURM_JOB_ID" "$MODE"
echo "Pulling official prebuilt EvalPlus v0.3.1 image (no local Dockerfile build)."
"${PODMAN[@]}" pull "$IMAGE"
echo 'Image metadata:'
"${PODMAN[@]}" image inspect "$IMAGE" --format '{{.Id}} {{.RepoDigests}}'

WORK="$BASE/work"
mkdir -p "$WORK"
chmod 700 "$WORK"

"${PODMAN[@]}" run --rm --pull=never \
  --userns=host --cgroupns=host \
  --network=none --read-only \
  --cap-drop=ALL --security-opt=no-new-privileges \
  --pids-limit=128 \
  --tmpfs /tmp:rw,nosuid,nodev,size=256m \
  --volume "$WORK:/work:rw,Z" \
  "$IMAGE" python3 -c \
  'from importlib.metadata import version; from evalplus.data import get_human_eval_plus; import pathlib; print("EvalPlus",version("evalplus")); x=get_human_eval_plus(); print("HumanEval+ tasks",len(x)); assert len(x)==164; pathlib.Path("/work/preflight_ok.txt").write_text("ok\n")'

[[ -s "$WORK/preflight_ok.txt" ]] || { echo 'Scratch volume preflight failed' >&2; exit 3; }
if [[ "$MODE" == preflight ]]; then
  echo 'PREFLIGHT SUCCESSFUL: evaluator imported, 164 problems loaded, scratch mount writable; generated solutions NOT executed.'
  exit 0
fi

# cache expected outputs; containers have no network, no added capabilities, and no
for style in "${styles[@]}"; do
  cp "$RESULTS/$style.jsonl" "$WORK/$style.jsonl"
  echo "Original $style solution SHA256:"
  sha256sum "$RESULTS/$style.jsonl"
  echo "Evaluating $style against HumanEval and HumanEval+."
  "${PODMAN[@]}" run --rm --pull=never \
    --userns=host --cgroupns=host \
    --network=none \
    --cap-drop=ALL --security-opt=no-new-privileges \
    --pids-limit=128 \
    --tmpfs /tmp:rw,exec,nosuid,nodev,size=2g \
    --volume "$WORK:/work:rw,Z" \
    --workdir /work \
    -e HF_HUB_OFFLINE=1 -e HF_DATASETS_OFFLINE=1 \
    "$IMAGE" python3 -m evalplus.evaluate \
      --dataset humaneval --samples "/work/$style.jsonl" --parallel 4

  if [[ -s "$WORK/$style.eval_results.json" ]]; then
      RES="$WORK/$style.eval_results.json"
  elif [[ -s "$WORK/${style}_eval_results.json" ]]; then
      RES="$WORK/${style}_eval_results.json"
  else
      echo "ERROR: no EvalPlus result JSON for $style" >&2
      ls -la "$WORK" >&2
      exit 4
  fi
  cp "$RES" "$RESULTS/${style}_eval_results.json"
  echo "Saved $RESULTS/${style}_eval_results.json"
done

python followup_eval/scripts/summarize_eval.py
echo 'EVALPLUS COMPLETED SUCCESSFULLY'
