$ErrorActionPreference = 'Stop'

# Use 127.0.0.1:8080 with explicit Host headers so PowerShell 5.1 works even
# when Windows DNS does not resolve *.localhost subdomains automatically.
$baseUrl      = 'http://127.0.0.1:8080'
$rateLimitHost = 'ratelimit.localhost'
$grafanaHost   = 'grafana.localhost'
$argocdHost    = 'argocd.localhost'

function Assert-HttpOk {
    param(
        [string]$Name,
        [string]$Path,
        [string]$HostHeader,
        [string]$Contains = ''
    )
    Write-Host "Checking $Name ($HostHeader$Path)..." -NoNewline
    $resp = Invoke-WebRequest -Uri "$baseUrl$Path" -Headers @{ Host = $HostHeader } -UseBasicParsing -TimeoutSec 15
    if ($resp.StatusCode -ne 200) {
        throw "$Name returned HTTP $($resp.StatusCode)"
    }
    if ($Contains -and ($resp.Content -notmatch [regex]::Escape($Contains))) {
        throw "$Name response did not contain expected text '$Contains'"
    }
    Write-Host ' OK' -ForegroundColor Green
}

Write-Host '=== 1. ArgoCD Application Health ===' -ForegroundColor Cyan
$appsJson = kubectl get applications -n argocd -o json
if ($LASTEXITCODE -ne 0) {
    throw 'Failed to query ArgoCD Applications.'
}
$apps = ($appsJson | ConvertFrom-Json).items
if (-not $apps -or $apps.Count -eq 0) {
    throw 'No ArgoCD Applications found in namespace argocd.'
}
$unhealthy = @()
foreach ($app in $apps) {
    $name = $app.metadata.name
    $sync = $app.status.sync.status
    $health = $app.status.health.status
    Write-Host ("  {0,-26} Sync={1,-10} Health={2}" -f $name, $sync, $health)
    if ($sync -ne 'Synced' -or $health -ne 'Healthy') {
        $unhealthy += "$name (Sync=$sync, Health=$health)"
    }
}
if ($unhealthy.Count -gt 0) {
    throw "Unhealthy ArgoCD Applications: $($unhealthy -join ', ')"
}

Write-Host "`n=== 2. Service Endpoints ===" -ForegroundColor Cyan
Assert-HttpOk -Name 'Rate Limiter /healthz' -Path '/healthz' -HostHeader $rateLimitHost -Contains 'OK'
Assert-HttpOk -Name 'Rate Limiter /metrics' -Path '/metrics' -HostHeader $rateLimitHost -Contains 'ratelimit_requests_total'
Assert-HttpOk -Name 'Grafana /api/health' -Path '/api/health' -HostHeader $grafanaHost -Contains 'ok'
Assert-HttpOk -Name 'ArgoCD /healthz' -Path '/healthz' -HostHeader $argocdHost -Contains 'ok'

Write-Host "`n=== 3. Rate Limiter Functional Check (200 -> 429) ===" -ForegroundColor Cyan
$testKey = "smoke:$([guid]::NewGuid().ToString('N').Substring(0, 8))"
$body = @{
    key         = $testKey
    cost        = 1
    capacity    = 2
    refillRate  = 0.01
    batchSize   = 2
    criticality = 'standard'
} | ConvertTo-Json

$codes = @()
for ($i = 1; $i -le 3; $i++) {
    try {
        $r = Invoke-WebRequest -Uri "$baseUrl/v1/check" -Headers @{ Host = $rateLimitHost } -Method Post -ContentType 'application/json' -Body $body -UseBasicParsing -TimeoutSec 10
        $codes += [int]$r.StatusCode
    } catch {
        if ($_.Exception.Response) {
            $codes += [int]$_.Exception.Response.StatusCode
        } else {
            throw $_
        }
    }
}
Write-Host ("  HTTP codes for key {0}: {1}" -f $testKey, ($codes -join ', '))
if ($codes[0] -ne 200 -or $codes[1] -ne 200 -or $codes[2] -ne 429) {
    throw "Expected [200, 200, 429], got [$($codes -join ', ')]"
}

Write-Host "`n=== 4. Prometheus Readiness ===" -ForegroundColor Cyan
$promReady = kubectl run --rm -i --restart=Never --quiet curl-smoke -n observability --image=curlimages/curl:8.11.1 -- -sf http://kube-prometheus-stack-prometheus.observability.svc.cluster.local:9090/-/ready
if ($LASTEXITCODE -ne 0 -or $promReady -notmatch 'Ready') {
    Write-Warning "Prometheus readiness probe returned: $promReady"
} else {
    Write-Host "  Prometheus: $promReady" -ForegroundColor Green
}

Write-Host "`nAll smoke tests PASSED." -ForegroundColor Green
