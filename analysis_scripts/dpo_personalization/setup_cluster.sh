#!/usr/bin/env bash
## Anna Mokhova
set -euo pipefail
cd "$(dirname "$0")"
python3 -m venv --copies .venv
source .venv/bin/activate
python -m pip install --upgrade pip
python -m pip install -r requirements_gpu.txt
python scripts/00_validate_inputs.py
python scripts/01_prepare_data.py
mkdir -p output/logs
printf '\nReady; to submit jobs run: bash submit_all.sh\n'
