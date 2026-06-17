# Deploy AgentDealRoom to Pharos Atlantic Testnet
#
# Prerequisites:
#   - Foundry installed (cast, forge)
#   - Testnet PHRS from https://testnet.pharosnetwork.xyz/
#   - Set PRIVATE_KEY in .env (see .env.example)

$ErrorActionPreference = "Stop"
. "$PSScriptRoot\wallet-utils.ps1"
. "$PSScriptRoot\load-env.ps1"

$rpc = if ($env:RPC_URL) { $env:RPC_URL } else { "https://atlantic.dplabs-internal.com" }
$chainId = 688689
$explorerApi = "https://api.socialscan.io/pharos-atlantic-testnet/v1/explorer/command_api/contract"

if (-not $env:PRIVATE_KEY -or $env:PRIVATE_KEY -eq "0xYOUR_PRIVATE_KEY_HERE") {
    Write-Error "Set PRIVATE_KEY in .env (copy from .env.example)."
}

Set-Location $PSScriptRoot\..

Write-Host "Deployer:" (cast wallet address --private-key $env:PRIVATE_KEY)
Write-Host "Balance:" (cast balance (cast wallet address --private-key $env:PRIVATE_KEY) --rpc-url $rpc --ether) "PHRS"

forge script script/DeployAgentDealRoom.s.sol:DeployAgentDealRoom `
    --rpc-url $rpc `
    --private-key $env:PRIVATE_KEY `
    --broadcast

$broadcast = Get-Content "broadcast/DeployAgentDealRoom.s.sol/688689/run-latest.json" | ConvertFrom-Json
$address = $broadcast.transactions[0].contractAddress
Write-Host "Deployed AgentDealRoom at: $address"

# Save address to .env for smoke tests
$envFile = Join-Path $PSScriptRoot "..\.env"
if (Test-Path $envFile) {
    Set-EnvFileValue -EnvFile $envFile -Name "DEAL_ROOM" -Value $address
    Write-Host "Updated .env DEAL_ROOM=$address"
}

Start-Sleep -Seconds 12

forge verify-contract $address src/AgentDealRoom.sol:AgentDealRoom `
    --chain-id $chainId `
    --verifier-url $explorerApi `
    --verifier blockscout

Write-Host "Explorer: https://atlantic.pharosscan.xyz/address/$address"
