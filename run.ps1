# Runs every collector in collectors/ (one failing does not stop the others), then rebuilds the dashboard data.
$ErrorActionPreference = 'Continue'
foreach ($collector in (Get-ChildItem -Path (Join-Path $PSScriptRoot 'collectors') -Filter *.ps1 | Sort-Object Name)) {
    Write-Host "== $($collector.BaseName)"
    try { & $collector.FullName } catch {
        Write-Warning "$($collector.BaseName) failed: $($_.Exception.Message)"
        # Also as a note on the run's own page on GitHub, because the run itself still counts as a success.
        if ($env:GITHUB_ACTIONS) { Write-Host "::warning title=$($collector.BaseName) failed::$($_.Exception.Message -replace '\s+', ' ')" }
    }
}
Write-Host '== build'
& (Join-Path $PSScriptRoot 'build.ps1')
