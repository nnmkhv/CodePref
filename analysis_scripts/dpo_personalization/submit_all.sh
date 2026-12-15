#!/usr/bin/env bash
## Anna Mokhova
# because evaluation executes generated model code and needs sandbox approval.
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p output/logs
soft_p=$(sbatch --parsable slurm/soft_pragmatic.sbatch)
soft_e=$(sbatch --parsable slurm/soft_efficient.sbatch)
neg_p=$(sbatch --parsable slurm/rationales_pragmatic.sbatch)
neg_e=$(sbatch --parsable slurm/rationales_efficient.sbatch)
dpo_p=$(sbatch --parsable --dependency="afterok:${soft_p}:${neg_p}" slurm/dpo_pragmatic.sbatch)
dpo_e=$(sbatch --parsable --dependency="afterok:${soft_e}:${neg_e}" slurm/dpo_efficient.sbatch)
he_p=$(sbatch --parsable --dependency="afterok:${dpo_p}" slurm/humaneval_pragmatic.sbatch)
he_e=$(sbatch --parsable --dependency="afterok:${dpo_e}" slurm/humaneval_efficient.sbatch)
novel=$(sbatch --parsable --dependency="afterok:${dpo_p}:${dpo_e}" slurm/novel_compare.sbatch)
printf 'soft pragmatic=%s efficient=%s\n' "$soft_p" "$soft_e"
printf 'negative rationales pragmatic=%s efficient=%s\n' "$neg_p" "$neg_e"
printf 'DPO pragmatic=%s efficient=%s\n' "$dpo_p" "$dpo_e"
printf 'HumanEval generation pragmatic=%s efficient=%s\n' "$he_p" "$he_e"
printf 'Novel code comparisons=%s\n' "$novel"
printf '\nEvalPlus execution is NOT auto-submitted: see README sandbox instructions.\n'
