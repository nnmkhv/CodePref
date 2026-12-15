## Anna Mokhova
$ErrorActionPreference='Stop'
Set-Location $PSScriptRoot
Write-Host 'Validating the new, filtered CodePref sources and cluster memberships...'
py -3 .\scripts\00_validate_inputs.py
if ($LASTEXITCODE -ne 0) { throw 'Validation failed.' }
Write-Host 'Creating cluster-specific soft distributions and human rationale candidates...'
py -3 .\scripts\01_prepare_data.py
if ($LASTEXITCODE -ne 0) { throw 'Preparation failed.' }
Write-Host 'Done: .\output\data\ contains train/val JSONL for both engineer styles.'
Write-Host 'Actual 30B LoRA/DPO training requires a capable GPU, preferably the SLURM cluster.'
