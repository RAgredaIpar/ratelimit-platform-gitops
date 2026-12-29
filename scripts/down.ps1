$ErrorActionPreference = 'Stop'

$clusterName = 'ratelimit-platform'

if (-not (Get-Command k3d -ErrorAction SilentlyContinue)) {
    Write-Error 'k3d is not installed or not in PATH.'
    exit 1
}

$existing = k3d cluster list --no-headers 2>$null
if ($existing -match "^$clusterName\b") {
    Write-Host "Deleting k3d cluster '$clusterName'..." -ForegroundColor Cyan
    k3d cluster delete $clusterName
    if ($LASTEXITCODE -ne 0) {
        exit $LASTEXITCODE
    }
    Write-Host "Cluster '$clusterName' deleted cleanly." -ForegroundColor Green
} else {
    Write-Host "Cluster '$clusterName' does not exist. Nothing to delete." -ForegroundColor Yellow
}
