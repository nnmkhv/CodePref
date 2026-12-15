#!/usr/bin/env bash
## Anna Mokhova
#SBATCH --job-name=cp_real_pref_plots
#SBATCH --partition=cpu
#SBATCH --qos=cpu
#SBATCH --cpus-per-task=2
#SBATCH --mem=8G
#SBATCH --time=00:40:00
#SBATCH --output=output/logs/analysis_preference/%x-%j.out
#SBATCH --error=output/logs/analysis_preference/%x-%j.err
set -euo pipefail
source slurm/common_env.sh
python analysis_preference/02_analyze_and_plot.py
