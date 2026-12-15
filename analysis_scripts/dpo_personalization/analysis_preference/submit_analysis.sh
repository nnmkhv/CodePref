#!/usr/bin/env bash
## Anna Mokhova
set -euo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
ROOT=.
if [[ ! -s output/analysis_preference/heldout_pairs.jsonl ]]; then
  echo 'Missing validation rows. Run .venv/bin/python analysis_preference/00_prepare_holdout.py' >&2; exit 1
fi
if [[ -f output/analysis_preference/model_predictions_validation.csv ]]; then
  echo 'Final predictions already exist; refusing to run again. Plot only or archive old file first.' >&2; exit 1
fi
for style in pragmatic efficient; do
  for ckpt in output/$style/dpo_rationales/final_adapter output/$style/soft_labels/best_adapter; do
    test -f "$ckpt/adapter_config.json" || { echo "Missing adapter $ckpt" >&2; exit 1; }
  done
done
mkdir -p output/logs/analysis_preference
jid_score="$(sbatch --parsable analysis_preference/slurm/score_preference.sbatch)"
jid_plots="$(sbatch --parsable --dependency="afterok:$jid_score" analysis_preference/slurm/plot_preference.sbatch)"
manifest="output/logs/analysis_preference/job_ids_$(date +%Y%m%d_%H%M%S).tsv"
printf 'stage\tjob_id\tdepends_on\tstdout\tstderr\n' > "$manifest"
printf 'prediction\t%s\t-\toutput/logs/analysis_preference/cp_real_pref_val-%s.out\toutput/logs/analysis_preference/cp_real_pref_val-%s.err\n' "$jid_score" "$jid_score" "$jid_score" >> "$manifest"
printf 'plots\t%s\t%s\toutput/logs/analysis_preference/cp_real_pref_plots-%s.out\toutput/logs/analysis_preference/cp_real_pref_plots-%s.err\n' "$jid_plots" "$jid_score" "$jid_plots" "$jid_plots" >> "$manifest"
printf 'Submitted prediction job %s and dependent plots job %s\nManifest: %s\n' "$jid_score" "$jid_plots" "$manifest"
