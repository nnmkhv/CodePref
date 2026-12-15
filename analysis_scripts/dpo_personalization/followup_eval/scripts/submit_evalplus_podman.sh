#!/usr/bin/env bash
## Anna Mokhova
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."
mkdir -p output/logs/followup_eval
if [[ "${1:-}" == '--build-only' ]]; then
  EXTRA='CODEPREF_BUILD_ONLY=1'
  STAGE='build_only'
elif [[ "${1:-}" == '--approved-evaluation' ]]; then
  EXTRA='EVALPLUS_SANDBOX_APPROVED=YES'
  STAGE='evaluation'
else
  echo "Usage: bash followup_eval/scripts/submit_evalplus_podman.sh --build-only|--approved-evaluation" >&2
  echo 'Use --approved-evaluation ONLY after confirming permission with UKP IT.' >&2
  exit 2
fi
out=$(sbatch --parsable --export="ALL,$EXTRA" followup_eval/slurm/run_evalplus_podman.sbatch)
id="${out%%;*}"
[[ "$id" =~ ^[0-9]+$ ]] || { echo "Unexpected sbatch response: $out" >&2; exit 1; }
manifest=output/logs/followup_eval/evalplus_job_ids.tsv
if [[ ! -e "$manifest" ]]; then printf 'stage\tjob_id\tlog_stdout\tlog_stderr\n' > "$manifest"; fi
printf '%s\t%s\t%s\t%s\n' "$STAGE" "$id" "output/logs/followup_eval/cp_evalplus-$id.out" "output/logs/followup_eval/cp_evalplus-$id.err" >> "$manifest"
echo "Submitted $STAGE job $id"
echo "Manifest: $manifest"
