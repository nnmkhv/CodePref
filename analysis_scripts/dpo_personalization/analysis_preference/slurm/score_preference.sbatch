#!/usr/bin/env bash
## Anna Mokhova
#SBATCH --job-name=cp_real_pref_val
#SBATCH --partition=gpu
#SBATCH --qos=gpu
#SBATCH --gres=gpu:h200nvl:1
#SBATCH --cpus-per-task=8
#SBATCH --mem=128G
#SBATCH --time=1-00:00:00
#SBATCH --output=output/logs/analysis_preference/%x-%j.out
#SBATCH --error=output/logs/analysis_preference/%x-%j.err
set -euo pipefail
source slurm/common_env.sh
export HF_HOME="output/.hf_cache"
export TOKENIZERS_PARALLELISM=false
python analysis_preference/01_predict_ratings.py --include-soft
