# Loads variables from .env in the project root into the current PowerShell session.
# Usage (from repo root):
#   . .\scripts\load-env.ps1

$ErrorActionPreference = "Stop"

$repoRoot = Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot\wallet-utils.ps1"
$envFile = Join-Path $repoRoot ".env"

if (-not (Test-Path $envFile)) {
    Write-Warning ".env not found at $envFile"
    Write-Warning "Copy .env.example to .env and add your PRIVATE_KEY."
    return
}

Get-Content $envFile | ForEach-Object {
    $line = $_.Trim()
    if ($line -eq "" -or $line.StartsWith("#")) { return }

    $eq = $line.IndexOf("=")
    if ($eq -lt 1) { return }

    $name = $line.Substring(0, $eq).Trim()
    $value = $line.Substring($eq + 1).Trim()

    if ($value.StartsWith('"') -and $value.EndsWith('"')) {
        $value = $value.Substring(1, $value.Length - 2)
    }

    if ($value -ne "") {
        Set-Item -Path "env:$name" -Value $value
        if ($name -eq "DEAL_ROOM") {
            Set-Item -Path "env:DEAL_ROOM_CONTRACT" -Value $value
        }
        if ($name -eq "DEAL_ROOM_CONTRACT" -and -not $env:DEAL_ROOM) {
            Set-Item -Path "env:DEAL_ROOM" -Value $value
        }
    }
}

Write-Host "Loaded .env from $envFile"

if ($env:PRIVATE_KEY -and $env:PRIVATE_KEY -ne "0xYOUR_PRIVATE_KEY_HERE") {
    Ensure-FoundryInPath
    $addr = cast wallet address --private-key $env:PRIVATE_KEY 2>$null
    if ($addr) { Write-Host "PRIVATE_KEY -> $addr" }
}
if ($env:POSTER_KEY) {
    Ensure-FoundryInPath
    $poster = cast wallet address --private-key $env:POSTER_KEY 2>$null
    if ($poster) { Write-Host "POSTER_KEY -> $poster" }
}
if ($env:WORKER_KEY) {
    Ensure-FoundryInPath
    $worker = cast wallet address --private-key $env:WORKER_KEY 2>$null
    if ($worker) { Write-Host "WORKER_KEY -> $worker" }
}
