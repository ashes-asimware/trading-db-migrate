<#
.SYNOPSIS
Creates, starts and checks a trading PostgreSQL database in Docker Desktop.

.DESCRIPTION
On the first run, writes .env with random passwords and free ports. Safe to run
again: it keeps the existing .env and data.

.EXAMPLE
powershell -ExecutionPolicy Bypass -File .\scripts\setup.ps1
powershell -ExecutionPolicy Bypass -File .\scripts\setup.ps1 -Environment prod
#>
param(
    [ValidateSet('preprod', 'prod')]
    [string]$Environment = 'preprod'
)

# Works in Windows PowerShell 5.1. Keep this file ASCII.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$envFile = Join-Path $root '.env'

function New-Password {
    $chars = 'abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789'
    $rng = [System.Security.Cryptography.RandomNumberGenerator]::Create()
    $byte = New-Object byte[] 1
    $limit = 256 - (256 % $chars.Length)
    $password = ''
    while ($password.Length -lt 32) {
        $rng.GetBytes($byte)
        # Skip values that would make some characters more likely than others.
        if ($byte[0] -lt $limit) { $password += $chars[$byte[0] % $chars.Length] }
    }
    $rng.Dispose()
    return $password
}

function Test-PortOpen([int]$Port) {
    $client = New-Object System.Net.Sockets.TcpClient
    try { $client.Connect('127.0.0.1', $Port); return $true }
    catch { return $false }
    finally { $client.Close() }
}

function Test-PortFree([int]$Port) {
    if (Test-PortOpen $Port) { return $false }
    # Also catches ports that Windows has reserved.
    $listener = New-Object System.Net.Sockets.TcpListener ([System.Net.IPAddress]::Loopback, $Port)
    $listener.ExclusiveAddressUse = $true
    try { $listener.Start(); return $true }
    catch { return $false }
    finally { $listener.Stop() }
}

function Find-Port([int[]]$Candidates) {
    foreach ($port in $Candidates) {
        if (Test-PortFree $port) { return $port }
    }
    throw "None of these ports is free: $($Candidates -join ', ')"
}

function Test-Docker {
    # Windows PowerShell turns redirected error output into exceptions under 'Stop'.
    $ErrorActionPreference = 'Continue'
    if (-not (Get-Command docker -ErrorAction SilentlyContinue)) { return $false }
    docker info *> $null
    return ($LASTEXITCODE -eq 0)
}

if (-not (Test-Docker)) {
    throw 'Docker is not running. Start Docker Desktop, wait until it says "Engine running", then run this again.'
}

if (-not (Test-Path $envFile)) {
    $lines = @(
        '# Created by scripts/setup.ps1. Contains passwords: do not commit or share.'
        "PREPROD_PORT=$(Find-Port 5432, 5433)"
        "PROD_PORT=$(Find-Port 5434, 5435, 5436)"
    )
    foreach ($name in 'PREPROD', 'PROD') {
        foreach ($role in 'ADMIN', 'OWNER', 'APP', 'READONLY') {
            $lines += "${name}_${role}_PASSWORD=$(New-Password)"
        }
    }
    [System.IO.File]::WriteAllLines($envFile, [string[]]$lines)
    Write-Host 'Created .env with new random passwords.'
}

Push-Location $root
try {
    docker compose up -d --wait --wait-timeout 180 $Environment
    if ($LASTEXITCODE -ne 0) {
        throw "The $Environment database did not start. See: docker compose logs $Environment"
    }

    docker compose exec -T $Environment bash /db/sql/verify.sh
    if ($LASTEXITCODE -ne 0) { throw "The $Environment database started, but a check failed. See the error above." }

    $portLine = Get-Content $envFile | Where-Object { $_ -match "^$($Environment.ToUpper())_PORT=" }
    $port = [int]($portLine -split '=')[1]
    if (-not (Test-PortOpen $port)) { throw "Port $port is not reachable from this computer." }
}
finally {
    Pop-Location
}

Write-Host ''
Write-Host "The $Environment database is ready." -ForegroundColor Green
Write-Host "  Host: localhost   Port: $port   Database: trading"
Write-Host '  Users: trading_owner, trading_app, trading_readonly (passwords are in .env)'
