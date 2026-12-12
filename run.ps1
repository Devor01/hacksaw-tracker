# Runs every collector in collectors/ (one failing does not stop the others), then rebuilds the dashboard data.
$ErrorActionPreference = 'Continue'
foreach ($collector in (Get-ChildItem -Path (Join-Path $PSScriptRoot 'collectors') -Filter *.ps1 | Sort-Object Name)) {
    Write-Host "== $($collector.BaseName)"
    try { & $collector.FullName } catch { Write-Warning "$($collector.BaseName) failed: $($_.Exception.Message)" }
}
Write-Host '== build'
& (Join-Path $PSScriptRoot 'build.ps1')
