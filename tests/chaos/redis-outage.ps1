$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$k6Dir = Join-Path $repoRoot 'tests\k6'
$containerName = 'k6-chaos-redis'

Write-Host '=== Chaos Scenario: Redis Outage & Circuit Breaker Recovery ===' -ForegroundColor Cyan

# Ensure clean container name
docker rm -f $containerName 2>$null | Out-Null

Write-Host '1. Starting continuous k6 load (chaos-redis.js)...' -ForegroundColor Cyan
docker run -d --name $containerName -v "${k6Dir}:/scripts" grafana/k6:latest run /scripts/chaos-redis.js | Out-Null
if ($LASTEXITCODE -ne 0) {
    throw 'Failed to start grafana/k6 container.'
}

try {
    Start-Sleep -Seconds 5

    Write-Host '2. Scaling deployment/redis to 0 in namespace ratelimit...' -ForegroundColor Yellow
    kubectl scale deployment/redis -n ratelimit --replicas=0
    if ($LASTEXITCODE -ne 0) { throw 'Failed to scale Redis down.' }

    Write-Host '3. Waiting for circuit breaker to trip and Prometheus alerts to fire (up to 60s)...' -ForegroundColor Cyan
    $deadline = (Get-Date).AddSeconds(60)
    $alertsObserved = @()
    while ((Get-Date) -lt $deadline) {
        $rawAlerts = kubectl run --rm -i --restart=Never --quiet prom-alert-check -n observability --image=curlimages/curl:8.11.1 -- -sf http://kube-prometheus-stack-prometheus.observability.svc.cluster.local:9090/api/v1/alerts 2>$null
        if ($LASTEXITCODE -eq 0 -and $rawAlerts) {
            $parsed = $rawAlerts | ConvertFrom-Json
            $firing = $parsed.data.alerts | Where-Object { $_.state -eq 'firing' } | ForEach-Object { $_.labels.alertname } | Sort-Object -Unique
            $alertsObserved = $firing
            Write-Host ("   Firing alerts: {0}" -f ($(if ($firing) { $firing -join ', ' } else { 'none yet' })))
            if (($firing -contains 'RateLimiterCircuitBreakerOpen') -and ($firing -contains 'RedisDown')) {
                break
            }
        }
        Start-Sleep -Seconds 5
    }

    Write-Host '4. Probing fail-open (standard) vs fail-closed (critical) behavior...' -ForegroundColor Cyan
    $stdBody = @{ key = "probe:std:$([guid]::NewGuid().ToString('N').Substring(0,6))"; cost = 1; capacity = 10; refillRate = 5; batchSize = 5; criticality = 'standard' } | ConvertTo-Json
    $critBody = @{ key = "probe:crit:$([guid]::NewGuid().ToString('N').Substring(0,6))"; cost = 1; capacity = 10; refillRate = 5; batchSize = 5; criticality = 'critical' } | ConvertTo-Json

    $stdResp = Invoke-WebRequest -Uri 'http://127.0.0.1:8080/v1/check' -Headers @{ Host = 'ratelimit.localhost' } -Method Post -ContentType 'application/json' -Body $stdBody -UseBasicParsing -TimeoutSec 10
    Write-Host "   Standard request: HTTP $($stdResp.StatusCode) Body=$($stdResp.Content.Trim())" -ForegroundColor Green

    $critStatus = 0
    $critContent = ''
    try {
        $cr = Invoke-WebRequest -Uri 'http://127.0.0.1:8080/v1/check' -Headers @{ Host = 'ratelimit.localhost' } -Method Post -ContentType 'application/json' -Body $critBody -UseBasicParsing -TimeoutSec 10
        $critStatus = [int]$cr.StatusCode
        $critContent = $cr.Content.Trim()
    } catch {
        if ($_.Exception.Response) {
            $critStatus = [int]$_.Exception.Response.StatusCode
            $reader = New-Object System.IO.StreamReader($_.Exception.Response.GetResponseStream())
            $critContent = $reader.ReadToEnd().Trim()
        } else {
            throw $_
        }
    }
    Write-Host "   Critical request: HTTP $critStatus Body=$critContent" -ForegroundColor Yellow
} finally {
    Write-Host '5. Restoring deployment/redis to 1 replica...' -ForegroundColor Cyan
    kubectl scale deployment/redis -n ratelimit --replicas=1 | Out-Null
    kubectl rollout status deployment/redis -n ratelimit --timeout=90s
}

Write-Host '6. Waiting for k6 chaos run to finish...' -ForegroundColor Cyan
docker wait $containerName | Out-Null
docker logs $containerName
$k6Exit = docker inspect $containerName --format '{{.State.ExitCode}}'
docker rm -f $containerName 2>$null | Out-Null

if ([int]$k6Exit -ne 0) {
    throw "k6 chaos-redis.js exited with code $k6Exit"
}
Write-Host "Chaos scenario completed. Observed firing alerts: $($alertsObserved -join ', ')" -ForegroundColor Green
