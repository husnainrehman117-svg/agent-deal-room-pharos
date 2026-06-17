# Full lifecycle smoke test (local Anvil or Atlantic testnet)
#
# Prerequisites:
#   .\scripts\setup-wallets.ps1   (Atlantic — creates/funds worker)
#
# Local Anvil:
#   1. anvil --port 8545
#   2. Deploy contract, set DEAL_ROOM in .env or use default
#   3. .\scripts\smoke-lifecycle.ps1

$ErrorActionPreference = "Stop"
. "$PSScriptRoot\wallet-utils.ps1"
. "$PSScriptRoot\load-env.ps1"

$rpc = if ($env:RPC_URL) { $env:RPC_URL } elseif ($env:RPC) { $env:RPC } else { "http://127.0.0.1:8545" }
$isLocal = $rpc -match '127\.0\.0\.1|localhost'

$dealRoom = if ($env:DEAL_ROOM) { $env:DEAL_ROOM } else {
    if ($isLocal) { "0x5FbDB2315678afecb367f032d93F642f64180aa3" }
    else { throw "Set DEAL_ROOM in .env for Atlantic testnet smoke tests." }
}

if ($isLocal) {
    $posterKey = if ($env:POSTER_KEY) { $env:POSTER_KEY } else { "0xac0974bec39a17e36ba4a6b4d238ff944bacb478cbed5efcae784d7bf4f2ff80" }
    $workerKey = if ($env:WORKER_KEY) { $env:WORKER_KEY } else { "0x5de4111afa1a4b94908f83103eb1f1706367c2e68ca870fc3fb9a804cdab365a" }
} else {
    if (-not $env:POSTER_KEY -and -not $env:PRIVATE_KEY) {
        throw "Run .\scripts\setup-wallets.ps1 first."
    }
    $posterKey = if ($env:POSTER_KEY) { $env:POSTER_KEY } else { $env:PRIVATE_KEY }
    if (-not $env:WORKER_KEY) {
        throw "WORKER_KEY not set. Run .\scripts\setup-wallets.ps1 first."
    }
    $workerKey = $env:WORKER_KEY
}

$poster = Get-WalletAddress -PrivateKey $posterKey
$worker = Get-WalletAddress -PrivateKey $workerKey

if ($poster -eq $worker) {
    throw "Poster and worker must be different wallets."
}

Write-Host "=== agent-deal-room smoke test ==="
Write-Host "RPC: $rpc"
Write-Host "Contract: $dealRoom"
Write-Host "Poster: $poster"
Write-Host "Worker: $worker"

if (-not $isLocal) {
    $workerBal = Get-PhrsBalance -Address $worker -RpcUrl $rpc
    if ($workerBal -lt 0.001) {
        throw "Worker balance too low ($workerBal PHRS). Run .\scripts\setup-wallets.ps1"
    }
}

$descHash = cast keccak "Analyze wallet 0x742d35Cc6634C0532925a3b844Bc9e7595f0bEb and produce risk report"
$deadline = [int64]([DateTimeOffset]::UtcNow.ToUnixTimeSeconds() + 86400)
$budget = "0.05ether"
$capHash = cast keccak 'wallet-analysis,pharos-skill-engine'
$deliveryHash = cast keccak 'delivery:sample-risk-report-v1'

try {
    Write-Host "`n[1/6] Post bounty..."
    Invoke-CastSend -Label "post-bounty" -CastArgs @(
        $dealRoom, "postBounty(bytes32,uint256)", $descHash, $deadline,
        "--value", $budget, "--private-key", $posterKey, "--rpc-url", $rpc
    ) | Out-Null

    $bountyId = [int](cast call $dealRoom "bountyCount()(uint256)" --rpc-url $rpc) - 1
    Write-Host "  bountyId: $bountyId"

    Write-Host "`n[2/6] Submit bid..."
    $priceWei = cast to-wei 0.04 ether
    Invoke-CastSend -Label "submit-bid" -CastArgs @(
        $dealRoom, "submitBid(uint256,uint256,uint256,bytes32)",
        $bountyId, $priceWei, 300, $capHash,
        "--private-key", $workerKey, "--rpc-url", $rpc
    ) | Out-Null

    Write-Host "`n[3/6] Accept bid..."
    Invoke-CastSend -Label "accept-bid" -CastArgs @(
        $dealRoom, "acceptBid(uint256,uint256)", $bountyId, 0,
        "--private-key", $posterKey, "--rpc-url", $rpc
    ) | Out-Null

    $workerBefore = Get-PhrsBalance -Address $worker -RpcUrl $rpc

    Write-Host "`n[4/6] Submit delivery..."
    Invoke-CastSend -Label "submit-delivery" -CastArgs @(
        $dealRoom, "submitDelivery(uint256,bytes32)", $bountyId, $deliveryHash,
        "--private-key", $workerKey, "--rpc-url", $rpc
    ) | Out-Null

    Write-Host "`n[5/6] Release payment..."
    Invoke-CastSend -Label "release-payment" -CastArgs @(
        $dealRoom, "releasePayment(uint256)", $bountyId,
        "--private-key", $posterKey, "--rpc-url", $rpc
    ) | Out-Null

    $workerAfter = Get-PhrsBalance -Address $worker -RpcUrl $rpc
    Write-Host "  worker balance change: $($workerAfter - $workerBefore) PHRS"

    Write-Host "`n[6/6] Agent stats..."
    $stats = cast call $dealRoom "getAgentStats(address)(uint256,uint256,uint256)" $worker --rpc-url $rpc
    Write-Host "  $stats"

    $completed = ($stats -split '\s+')[0]
    if ([int]$completed -lt 1) {
        throw "Expected completed >= 1, got stats: $stats"
    }

    Write-Host "`n=== SMOKE TEST PASSED ==="
    exit 0
} catch {
    Write-Host "`n=== SMOKE TEST FAILED ===" -ForegroundColor Red
    Write-Host $_.Exception.Message -ForegroundColor Red
    exit 1
}
