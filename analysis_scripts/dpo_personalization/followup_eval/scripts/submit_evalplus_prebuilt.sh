#!/usr/bin/env bash
## Anna Mokhova
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/../.."
mkdir -p output/logs/followup_eval
case "${1:-}" in
  --preflight) MODE=preflight; APPROVAL=NO ;;
  --approved-evaluation) MODE=evaluate; APPROVAL=YES ;;
  *) echo 'Usage: bash followup_eval/scripts/submit_evalplus_prebuilt.sh --preflight | --approved-evaluation' >&2; exit 2 ;;
esac
job=$(sbatch --parsable \
    --export="ALL,CODEPREF_EVAL_MODE=$MODE,EVALPLUS_SANDBOX_APPROVED=$APPROVAL" \
    followup_eval/slurm/evalplus_prebuilt.sbatch)
job=${job%%;*}
[[ "$job" =~ ^[0-9]+$ ]] || { echo "Unexpected job ID: $job" >&2; exit 1; }
manifest=output/logs/followup_eval/evalplus_prebuilt_job_ids.tsv
[[ -e "$manifest" ]] || printf 'stage\tjob_id\tlog_stdout\tlog_stderr\n' > "$manifest"
printf '%s\t%s\t%s\t%s\n' "$MODE" "$job" "output/logs/followup_eval/cp_eval_prebuilt-$job.out" "output/logs/followup_eval/cp_eval_prebuilt-$job.err" >> "$manifest"
echo "Submitted $MODE job $job"
echo "Manifest: $manifest"
