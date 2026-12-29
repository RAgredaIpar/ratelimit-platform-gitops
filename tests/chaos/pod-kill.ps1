$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$k6Dir = Join-Path $repoRoot 'tests\k6'
$containerName = 'k6-chaos-podkill'

Write-Host '=== Chaos Scenario: Zero-Downtime Pod Kill Under Load ===' -ForegroundColor Cyan

docker rm -f $containerName 2>$null | Out-Null

Write-Host '1. Starting k6 baseline load in background...' -ForegroundColor Cyan
docker run -d --name $containerName -v "${k6Dir}:/scripts" grafana/k6:latest run /scripts/baseline.js | Out-Null
if ($LASTEXITCODE -ne 0) {
    throw 'Failed to start grafana/k6 container.'
}

Start-Sleep -Seconds 15

$targetPod = kubectl get pods -n ratelimit -l app.kubernetes.io/name=rate-limiter -o jsonpath='{.items[0].metadata.name}'
if (-not $targetPod) {
    docker rm -f $containerName 2>$null | Out-Null
    throw 'No rate-limiter pod found to delete.'
}

Write-Host "2. Deleting pod '$targetPod' mid-traffic..." -ForegroundColor Yellow
kubectl delete pod $targetPod -n ratelimit --grace-period=5
if ($LASTEXITCODE -ne 0) {
    throw "Failed to delete pod $targetPod"
}

Write-Host '3. Waiting for replacement pod to reach Ready state...' -ForegroundColor Cyan
kubectl rollout status deployment/rate-limiter -n ratelimit --timeout=90s

Write-Host '4. Waiting for k6 baseline run to finish...' -ForegroundColor Cyan
docker wait $containerName | Out-Null
docker logs $containerName
$k6Exit = docker inspect $containerName --format '{{.State.ExitCode}}'
docker rm -f $containerName 2>$null | Out-Null

if ([int]$k6Exit -ne 0) {
    throw "k6 baseline.js failed during pod kill (exit code $k6Exit)"
}
Write-Host 'Pod kill chaos test PASSED with zero 5xx errors.' -ForegroundColor Green
