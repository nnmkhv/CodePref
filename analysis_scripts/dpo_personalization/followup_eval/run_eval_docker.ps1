## Anna Mokhova
$ErrorActionPreference = 'Stop'
$here = Split-Path -Parent $MyInvocation.MyCommand.Path
Set-Location (Join-Path $here '..')
$results = (Resolve-Path (Join-Path $here '..\output\followup_eval\humaneval')).Path
$styles = @('pragmatic','efficient')
if (Test-Path (Join-Path $results 'base.jsonl')) { $styles += 'base' }
foreach ($style in $styles) {
    if (-not (Test-Path (Join-Path $results "$style.jsonl"))) {
        throw "Missing $style.jsonl in $results. Download the staged results from your cluster first."
    }
}
if (-not (Get-Command docker -ErrorAction SilentlyContinue)) { throw 'Docker Desktop is required for isolated EvalPlus execution.' }
$tag = 'codepref-evalplus:0.3.1'
& docker build -t $tag -f (Join-Path $here 'Dockerfile.evalplus') $here
if ($LASTEXITCODE -ne 0) { throw 'Docker build failed (dataset download/prefetch may require internet).' }
foreach ($style in $styles) {
    Write-Host "`n=== EvalPlus full HumanEval and HumanEval+: $style ==="
    & docker run --rm `
        --network none `
        --read-only `
        --cap-drop ALL `
        --security-opt no-new-privileges `
        --pids-limit 256 `
        --cpus 6 `
        --memory 16g `
        --shm-size 512m `
        --tmpfs '/tmp:rw,exec,nosuid,size=2g' `
        --mount "type=bind,source=$results,target=/results" `
        $tag `
        python -m evalplus.evaluate --dataset humaneval --samples "/results/$style.jsonl" --parallel 4
    if ($LASTEXITCODE -ne 0) { throw "EvalPlus failed for $style" }
}
Write-Host "`nBoth evaluations completed. Summarize using:"
Write-Host "py -3 `"$here\scripts\summarize_eval.py`""
