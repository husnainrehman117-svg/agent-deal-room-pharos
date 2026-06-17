# Create poster/worker wallets, fund worker, and save keys to .env
#
# Usage: .\scripts\setup-wallets.ps1
#   - POSTER_KEY defaults to PRIVATE_KEY (must be funded with PHRS)
#   - Creates WORKER_KEY if missing; funds worker with 0.01 PHRS for gas

$ErrorActionPreference = "Stop"
. "$PSScriptRoot\wallet-utils.ps1"
. "$PSScriptRoot\load-env.ps1"

$repoRoot = Split-Path $PSScriptRoot -Parent
$envFile = Join-Path $repoRoot ".env"
$rpc = if ($env:RPC_URL) { $env:RPC_URL } else { "https://atlantic.dplabs-internal.com" }
$fundAmount = if ($env:WORKER_FUND_AMOUNT) { $env:WORKER_FUND_AMOUNT } else { "0.01ether" }
$minBalance = [decimal]0.005

if (-not $env:PRIVATE_KEY -or $env:PRIVATE_KEY -eq "0xYOUR_PRIVATE_KEY_HERE") {
    throw "Set PRIVATE_KEY in .env first (funded Atlantic testnet wallet)."
}

# Poster = deployer wallet unless POSTER_KEY already set in .env
$filePosterKey = Get-EnvFileValue -EnvFile $envFile -Name "POSTER_KEY"
$posterKey = if ($filePosterKey) { $filePosterKey } else { $env:PRIVATE_KEY }
$poster = Get-WalletAddress -PrivateKey $posterKey
Set-EnvFileValue -EnvFile $envFile -Name "POSTER_KEY" -Value $posterKey

Write-Host "Poster: $poster"
Write-Host "Poster balance: $(Get-PhrsBalance -Address $poster -RpcUrl $rpc) PHRS"

# Worker: read from .env file first (ignore stale shell env)
$fileWorkerKey = Get-EnvFileValue -EnvFile $envFile -Name "WORKER_KEY"
$workerKey = $null
$worker = $null

if ($fileWorkerKey) {
    try {
        $workerKey = $fileWorkerKey
        $worker = Get-WalletAddress -PrivateKey $workerKey
        Write-Host "Using WORKER_KEY from .env -> $worker"
    } catch {
        Write-Warning "WORKER_KEY in .env is invalid; generating a new worker wallet."
        $workerKey = $null
    }
}

if (-not $workerKey) {
    $wallet = New-CastWallet
    $workerKey = $wallet.PrivateKey
    $worker = $wallet.Address
    Set-EnvFileValue -EnvFile $envFile -Name "WORKER_KEY" -Value $workerKey
    Write-Host "Created worker: $worker"
}

if (-not $worker) {
    $worker = Get-WalletAddress -PrivateKey $workerKey
}

if ($poster -eq $worker) {
    throw "Poster and worker must be different wallets."
}

$workerBal = Get-PhrsBalance -Address $worker -RpcUrl $rpc
Write-Host "Worker balance: $workerBal PHRS"

if ($workerBal -lt $minBalance) {
    Write-Host "Funding worker with $fundAmount from poster..."
    $fundArgs = @(
        $worker,
        "--value", $fundAmount,
        "--private-key", $posterKey,
        "--rpc-url", $rpc
    )
    Invoke-CastSend -Label "fund-worker" -CastArgs $fundArgs | Out-Null
    $workerBal = Get-PhrsBalance -Address $worker -RpcUrl $rpc
    Write-Host "Worker balance after fund: $workerBal PHRS"
}

Write-Host ""
Write-Host "=== Wallets configured in .env ==="
Write-Host "POSTER_KEY -> $poster"
Write-Host "WORKER_KEY -> $worker"
