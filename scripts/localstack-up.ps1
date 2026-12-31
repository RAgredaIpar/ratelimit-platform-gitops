param(
    [switch]$Destroy
)

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path -Parent $PSScriptRoot
$tfDir = Join-Path $repoRoot 'infra\terraform\environments\localstack'
$containerName = 'ratelimit-localstack'

if (-not (Get-Command docker -ErrorAction SilentlyContinue)) {
    throw 'docker is required.'
}
if (-not (Get-Command terraform -ErrorAction SilentlyContinue)) {
    throw 'terraform is required.'
}

if ($Destroy) {
    Write-Host '=== Destroying LocalStack Terraform resources and container ===' -ForegroundColor Cyan
    if (Test-Path (Join-Path $tfDir 'terraform.tfstate')) {
        terraform "-chdir=$tfDir" destroy -auto-approve -input=false
    }
    docker rm -f $containerName 2>$null | Out-Null
    Get-ChildItem -Path $tfDir -Force -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -eq '.terraform.lock.hcl' -or $_.Name -like 'terraform.tfstate*' } | Remove-Item -Force -ErrorAction SilentlyContinue
    Write-Host 'LocalStack torn down cleanly.' -ForegroundColor Green
    exit 0
}

Write-Host '=== 1. Starting ephemeral LocalStack container ===' -ForegroundColor Cyan
docker rm -f $containerName 2>$null | Out-Null
docker run -d --name $containerName -p 4566:4566 -e SERVICES=s3,kms,secretsmanager,sts localstack/localstack:4.0 | Out-Null
if ($LASTEXITCODE -ne 0) {
    throw 'Failed to start LocalStack container.'
}

Write-Host '2. Waiting for LocalStack health endpoint...' -ForegroundColor Cyan
$deadline = (Get-Date).AddSeconds(60)
$ready = $false
while ((Get-Date) -lt $deadline) {
    try {
        $health = Invoke-WebRequest -Uri 'http://127.0.0.1:4566/_localstack/health' -UseBasicParsing -TimeoutSec 10
        if ($health.StatusCode -eq 200) {
            $ready = $true
            break
        }
    } catch {
        Start-Sleep -Seconds 2
    }
}
if (-not $ready) {
    throw 'LocalStack did not become healthy within 60s.'
}

Write-Host '3. Running Terraform init, plan, and apply...' -ForegroundColor Cyan
terraform "-chdir=$tfDir" init -input=false
if ($LASTEXITCODE -ne 0) { throw 'terraform init failed.' }

terraform "-chdir=$tfDir" plan -input=false
if ($LASTEXITCODE -ne 0) { throw 'terraform plan failed.' }

terraform "-chdir=$tfDir" apply -auto-approve -input=false
if ($LASTEXITCODE -ne 0) { throw 'terraform apply failed.' }

Write-Host "`n=== LocalStack Outputs ===" -ForegroundColor Green
terraform "-chdir=$tfDir" output
