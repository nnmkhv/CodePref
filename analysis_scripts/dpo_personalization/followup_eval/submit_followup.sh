#!/usr/bin/env bash
## Anna Mokhova
set -euo pipefail
cd "$(dirname "$0")/.."
ROOT=.
source .venv/bin/activate
mkdir -p output/logs/followup_eval output/followup_eval/humaneval output/followup_eval/novel
for s in pragmatic efficient; do
  test -s "output/$s/dpo_rationales/final_adapter/adapter_config.json" || { echo "Missing final DPO adapter for $s" >&2; exit 2; }
  test -s "output/$s/humaneval/samples.jsonl" || { echo "Missing original HumanEval 164-sample file for $s" >&2; exit 2; }
done
python followup_eval/scripts/validate_stage.py
MANIFEST=output/logs/followup_eval/new_jobs.tsv
if [[ -s "$MANIFEST" ]]; then
  echo "Submission manifest already exists: $MANIFEST" >&2
  echo 'To avoid duplicate jobs, examine it. Rename it manually only when intentionally starting a new run.' >&2
  exit 3
fi
for script in new_novel_pragmatic new_novel_efficient; do
  grep -q 'gpu:h200nvl:1' "followup_eval/slurm/$script.sbatch" || { echo 'Missing H200 request' >&2;exit 4; }
done
id1="$(sbatch --parsable followup_eval/slurm/new_novel_pragmatic.sbatch)"
id1="${id1%%;*}"
[[ "$id1" =~ ^[0-9]+$ ]] || { echo "Bad SLURM response: $id1" >&2;exit 5; }
printf 'stage\tjob_id\tdependency\tstdout\tstderr\n' > "$MANIFEST"
printf 'pragmatic_novel\t%s\t%s\t%s\t%s\n' "$id1" 'none' "output/logs/followup_eval/cp2_novel_prag-$id1.out" "output/logs/followup_eval/cp2_novel_prag-$id1.err" >> "$MANIFEST"
id2="$(sbatch --parsable --dependency="afterok:$id1" followup_eval/slurm/new_novel_efficient.sbatch)"
id2="${id2%%;*}"
[[ "$id2" =~ ^[0-9]+$ ]] || { echo "Unexpected SLURM response for efficient: $id2; pragmatic already submitted as $id1" >&2;exit 5; }
printf 'efficient_novel_until_5\t%s\tafterok:%s\t%s\t%s\n' "$id2" "$id1" "output/logs/followup_eval/cp2_novel_effic-$id2.out" "output/logs/followup_eval/cp2_novel_effic-$id2.err" >> "$MANIFEST"
cat "$MANIFEST"
printf '\nThe 164 benchmark solutions were staged. HumanEval/HumanEval+ pass@1 requires isolated Docker evaluation.\n'
