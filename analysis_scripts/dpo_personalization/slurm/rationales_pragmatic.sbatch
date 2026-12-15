#!/usr/bin/env bash
## Anna Mokhova
#SBATCH --partition=gpu
#SBATCH --job-name=cp_rationale_pragmatic
#SBATCH --gres=gpu:h200nvl:1
#SBATCH --cpus-per-task=8
#SBATCH --mem=128G
#SBATCH --time=08:00:00
#SBATCH --output=output/logs/%x-%j.out
#SBATCH --error=output/logs/%x-%j.err

set -euo pipefail
source slurm/common_env.sh
python scripts/03_generate_llm_rationales.py --cluster pragmatic
