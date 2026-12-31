$ErrorActionPreference = 'Stop'

$clusterName = 'ratelimit-platform'
$argoCdChartVersion = '10.21.2'
$repoRoot = Split-Path -Parent $PSScriptRoot
$minDockerBytes = 4500000000

Write-Host '=== 1. Checking prerequisites ===' -ForegroundColor Cyan
foreach ($cmd in @('docker', 'k3d', 'kubectl', 'helm')) {
    if (-not (Get-Command $cmd -ErrorAction SilentlyContinue)) {
        throw "Required CLI '$cmd' is missing from PATH."
    }
}

$dockerMemRaw = docker info --format '{{.MemTotal}}'
if ($LASTEXITCODE -ne 0) {
    throw 'Docker Desktop is not running or unreachable.'
}
$dockerMemBytes = [int64]$dockerMemRaw
$dockerMemGiB = [math]::Round($dockerMemBytes / 1GB, 2)
Write-Host "  Docker allocated memory: $dockerMemGiB GiB"
if ($dockerMemBytes -lt $minDockerBytes) {
    throw "Docker Desktop needs at least 4.2 GiB RAM allocated (recommended: 6 GiB). Currently allocated: $dockerMemGiB GiB. Update Docker Desktop -> Settings -> Resources -> Memory."
}

Write-Host "`n=== 2. Ensuring k3d cluster '$clusterName' ===" -ForegroundColor Cyan
$existing = k3d cluster list --no-headers 2>$null
if ($existing -match "^$clusterName\b") {
    Write-Host "  Cluster '$clusterName' already exists. Reusing." -ForegroundColor Yellow
} else {
    k3d cluster create --config (Join-Path $repoRoot 'cluster\k3d-config.yaml')
    if ($LASTEXITCODE -ne 0) {
        throw 'Failed to create k3d cluster.'
    }
}

kubectl config use-context "k3d-$clusterName" | Out-Null

Write-Host "`n=== 3. Installing ArgoCD (chart $argoCdChartVersion) ===" -ForegroundColor Cyan
helm repo add argo https://argoproj.github.io/argo-helm --force-update | Out-Null
helm repo update argo | Out-Null

$argoValues = Join-Path $repoRoot 'platform\argocd\values-local.yaml'
helm upgrade --install argocd argo/argo-cd `
    --namespace argocd `
    --create-namespace `
    --version $argoCdChartVersion `
    -f $argoValues `
    --wait `
    --timeout 5m
if ($LASTEXITCODE -ne 0) {
    throw 'Failed to install ArgoCD.'
}

Write-Host "`n=== 4. Bootstrapping App-of-Apps ===" -ForegroundColor Cyan
kubectl apply -f (Join-Path $repoRoot 'gitops\bootstrap\project.yaml')
if ($LASTEXITCODE -ne 0) { throw 'Failed to apply ArgoCD AppProject.' }

kubectl apply -f (Join-Path $repoRoot 'gitops\bootstrap\root-app.yaml')
if ($LASTEXITCODE -ne 0) { throw 'Failed to apply ArgoCD root Application.' }

Write-Host "`n=== 5. Waiting for ArgoCD Applications to converge ===" -ForegroundColor Cyan
$deadline = (Get-Date).AddMinutes(12)
$expectedApps = @('namespaces', 'redis', 'kube-prometheus-stack', 'loki', 'tempo', 'otel-collector', 'observability-config', 'rate-limiter')
while ((Get-Date) -lt $deadline) {
    $raw = kubectl get applications -n argocd -o json 2>$null
    if ($LASTEXITCODE -eq 0 -and $raw) {
        $items = ($raw | ConvertFrom-Json).items
        $readyCount = 0
        $pending = @()
        foreach ($name in $expectedApps) {
            $app = $items | Where-Object { $_.metadata.name -eq $name }
            if ($app -and $app.status.sync.status -eq 'Synced' -and $app.status.health.status -eq 'Healthy') {
                $readyCount++
            } elseif ($app) {
                $pending += "${name}($($app.status.sync.status)/$($app.status.health.status))"
            } else {
                $pending += "${name}(Pending)"
            }
        }
        $detail = if ($pending.Count -gt 0) { " | waiting: $($pending -join ', ')" } else { '' }
        Write-Host ("  [{0:HH:mm:ss}] Synced & Healthy: {1}/{2}{3}" -f (Get-Date), $readyCount, $expectedApps.Count, $detail)
        if ($readyCount -eq $expectedApps.Count) {
            break
        }
    }
    Start-Sleep -Seconds 15
}

Write-Host "`n=== Platform Ready ===" -ForegroundColor Green
Write-Host "  Rate Limiter API : http://ratelimit.localhost:8080"
Write-Host "  Grafana LGTM UI  : http://grafana.localhost:8080 (admin / prom-operator)"
Write-Host "  ArgoCD UI        : http://argocd.localhost:8080"
Write-Host ""
Write-Host "Retrieve initial ArgoCD admin password:" -ForegroundColor Cyan
Write-Host "  [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String((kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}')))"
