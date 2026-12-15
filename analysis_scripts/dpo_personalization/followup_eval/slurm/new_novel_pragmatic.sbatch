#!/usr/bin/env bash
## Anna Mokhova
#SBATCH --job-name=cp2_novel_prag
#SBATCH --partition=gpu
#SBATCH --gres=gpu:h200nvl:1
#SBATCH --cpus-per-task=8
#SBATCH --mem=128G
#SBATCH --time=08:00:00
#SBATCH --output=output/logs/followup_eval/%x-%j.out
#SBATCH --error=output/logs/followup_eval/%x-%j.err
set -euo pipefail
source slurm/common_env.sh
python followup_eval/scripts/generate_novel.py --phase pragmatic --max-new-tokens 768
