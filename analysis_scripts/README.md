# Subjective Code Preferences in Experts and Large Language Models

This repository contains the analysis and model-training scripts supporting the manuscript.

## Repository structure

- `survey_analysis/`: Analyzes the expert survey responses on subjective coding preferences.
- `code_diff/`: Evaluates code-origin classification across different code representations and preference axes.
- `coding_preferences_metrics/`: Computes CS, SAS, disagreement and Jensen–Shannon scores, preference distributions and high-consensus robustness statistics.
- `bootstrap_analysis/`: Estimates uncertainty and pairwise statistical significance for disagreement, Jensen–Shannon and Spearman correlation scores.
- `preference_clustering/`: Identifies expert preference clusters and visualizes their stability, UMAP embeddings and preference profiles.
- `online_annotation/`: Scripts used for constructing the online annotations pages.
- `dpo_personalization/`: Implements cluster-specific soft-label learning, DPO fine-tuning and downstream evaluation of personalized coding models.
  - `scripts/`: Prepares training data, fine-tunes models and generates code and rationales for evaluation.
  - `analysis_preference/`: Evaluates and visualizes preference alignment between base models, personalized models and expert clusters.
    - `slurm/`: Contains cluster jobs for preference scoring and plotting.
  - `followup_eval/`: Evaluates functional correctness and compares generated code styles.
    - `scripts/`: Runs benchmark preparation, evaluation summaries and structural code comparisons.
    - `slurm/`: Contains cluster jobs for benchmark evaluation and novel code generation.
  - `environment/`: Records the original software dependencies.
  - `slurm/`: Contains cluster job scripts for training, rationale generation and code generation.
