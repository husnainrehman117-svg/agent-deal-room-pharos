# Shared wallet helpers for agent-deal-room scripts.

function Ensure-FoundryInPath {
    $foundryBin = "$env:USERPROFILE\.foundry\bin"
    if (Test-Path "$foundryBin\cast.exe") {
        $env:Path = "$foundryBin;$env:Path"
    } else {
        throw "Foundry not found. Install cast/forge first."
    }
}

function New-CastWallet {
    Ensure-FoundryInPath
    $output = cast wallet new 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0) {
        throw "cast wallet new failed: $output"
    }

    $address = if ($output -match 'Address:\s+(0x[a-fA-F0-9]{40})') { $Matches[1] } else { $null }
    $privateKey = if ($output -match 'Private key:\s+(0x[a-fA-F0-9]{64})') { $Matches[1] } else { $null }

    if (-not $address -or -not $privateKey) {
        throw "Failed to parse cast wallet new output.`n$output"
    }

    return [PSCustomObject]@{
        Address    = $address
        PrivateKey = $privateKey
    }
}

function Get-WalletAddress {
    param([string]$PrivateKey)
    Ensure-FoundryInPath
    $addr = cast wallet address --private-key $PrivateKey 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "Invalid private key: $addr"
    }
    return $addr.Trim()
}

function Get-PhrsBalance {
    param(
        [string]$Address,
        [string]$RpcUrl
    )
    Ensure-FoundryInPath
    $bal = cast balance $Address --rpc-url $RpcUrl --ether 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "Failed to read balance for ${Address}: $bal"
    }
    return [decimal]$bal
}

function Get-EnvFileValue {
    param(
        [string]$EnvFile,
        [string]$Name
    )
    if (-not (Test-Path $EnvFile)) { return $null }
    foreach ($line in Get-Content $EnvFile) {
        if ($line -match "^\s*$([regex]::Escape($Name))\s*=\s*(.*)$") {
            return $Matches[1].Trim()
        }
    }
    return $null
}

function Set-EnvFileValue {
    param(
        [string]$EnvFile,
        [string]$Name,
        [string]$Value
    )

    if (-not (Test-Path $EnvFile)) {
        throw ".env not found at $EnvFile"
    }

    $lines = Get-Content $EnvFile
    $updated = $false
    $newLines = foreach ($line in $lines) {
        if ($line -match "^\s*$([regex]::Escape($Name))\s*=") {
            $updated = $true
            "$Name=$Value"
        } else {
            $line
        }
    }

    if (-not $updated) {
        $newLines += "$Name=$Value"
    }

    Set-Content -Path $EnvFile -Value (($newLines -join "`n") + "`n")
    Set-Item -Path "env:$Name" -Value $Value
}

function Invoke-CastSend {
    param(
        [string]$Label,
        [string[]]$CastArgs
    )
    Ensure-FoundryInPath
    $json = & cast send @CastArgs --json 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "[$Label] cast send failed: $json"
    }

    $tx = $json | ConvertFrom-Json
    if ($tx.status -ne "0x1" -and $tx.status -ne 1) {
        throw "[$Label] transaction reverted: $($tx.transactionHash)"
    }

    Write-Host "  tx: $($tx.transactionHash)"
    return $tx
}
