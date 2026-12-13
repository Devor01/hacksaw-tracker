# Shared helpers, dot-sourced by every collector and by build.ps1.
# Must work in Windows PowerShell 5.1 (local runs) and PowerShell 7 (GitHub Actions).
# Every data file uses the same five columns: time, source, metric, series, value.

$ErrorActionPreference = 'Stop'
$Root = Split-Path -Parent $PSScriptRoot
$DataDir = Join-Path $Root 'data'
$Inv = [System.Globalization.CultureInfo]::InvariantCulture
$UserAgent = 'hacksaw-tracker/1.0 (personal market research)'

if ($PSVersionTable.PSVersion.Major -lt 6) {
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
}

function Get-TrackerConfig {
    Get-Content -Raw -Path (Join-Path $Root 'config.json') | ConvertFrom-Json
}

function Get-UtcStamp {
    (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ', $Inv)
}

# PowerShell 7 turns ISO date strings in JSON into DateTime objects; this gives back yyyy-MM-dd either way.
function ConvertTo-DateKey($Value) {
    if ($Value -is [datetime]) { return $Value.ToString('yyyy-MM-dd', $Inv) }
    return ([string]$Value).Substring(0, 10)
}

function New-Row([string]$Time, [string]$Source, [string]$Metric, [string]$Series, [double]$Value) {
    [pscustomobject]@{
        time   = $Time
        source = $Source
        metric = $Metric
        series = $Series
        value  = $Value.ToString('R', $Inv)
    }
}

# Appends rows to data/<File>. With -Upsert, an incoming row replaces any stored row with the same time, metric and series.
# Then it reads the file back and stops with an error unless every row kept and every new row is in it, value included,
# so a caller never goes on (for example to empty a Spindex paste) after a save that didn't fully land.
function Add-Rows([string]$File, [object[]]$Rows, [switch]$Upsert) {
    $Rows = @($Rows | Where-Object { $_ })
    if ($Rows.Count -eq 0) { Write-Host "  no new rows for $File"; return }
    $path = Join-Path $DataDir $File
    $existing = @()
    if (Test-Path $path) { $existing = @(Import-Csv -Path $path) }
    if ($Upsert) {
        $incoming = @{}
        foreach ($r in $Rows) { $incoming["$($r.time)|$($r.metric)|$($r.series)"] = $true }
        $existing = @($existing | Where-Object { -not $incoming.ContainsKey("$($_.time)|$($_.metric)|$($_.series)") })
    }
    $all = @($existing) + @($Rows)
    $all | Export-Csv -Path $path -NoTypeInformation -Encoding UTF8

    $back = @(Import-Csv -Path $path)
    if ($back.Count -ne $all.Count) { throw "$File should hold $($all.Count) rows after saving, but holds $($back.Count)" }
    $saved = @{}
    foreach ($r in $back) { $saved["$($r.time)|$($r.source)|$($r.metric)|$($r.series)|$($r.value)"] = $true }
    foreach ($r in $all) {
        if (-not $saved.ContainsKey("$($r.time)|$($r.source)|$($r.metric)|$($r.series)|$($r.value)")) {
            throw "$File is missing a row after saving: $($r.time) $($r.metric) $($r.series)"
        }
    }
    Write-Host "  wrote $($Rows.Count) rows to $File, read back and checked"
}

# GET or form-POST a JSON API, retrying twice on failure.
function Invoke-Json {
    param([string]$Uri, [hashtable]$Headers = @{}, [string]$Method = 'GET', [hashtable]$Form)
    $attempt = 0
    while ($true) {
        $attempt++
        try {
            $params = @{ Uri = $Uri; Method = $Method; Headers = $Headers; UserAgent = $UserAgent; TimeoutSec = 60; UseBasicParsing = $true }
            if ($Form) { $params.Body = $Form; $params.ContentType = 'application/x-www-form-urlencoded' }
            return Invoke-RestMethod @params
        } catch {
            if ($attempt -ge 3) { throw }
            Start-Sleep -Seconds (5 * $attempt)
        }
    }
}
