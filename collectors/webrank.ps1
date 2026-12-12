# Website popularity of crypto casinos, from the Tranco research ranking (tranco-list.eu, free, max 1 request/second).
# Tranco ranks are 30-day aggregates, so they move slowly. A lower rank means a more visited site.
. (Join-Path $PSScriptRoot '../lib/common.ps1')

$cfg = (Get-TrackerConfig).webrank
$rows = foreach ($domain in $cfg.domains) {
    try {
        $res = Invoke-Json -Uri "https://tranco-list.eu/api/ranks/domain/$domain"
        foreach ($r in @($res.ranks)) {
            New-Row (ConvertTo-DateKey $r.date) 'tranco' 'rank' $domain ([double]$r.rank)
        }
    } catch {
        Write-Warning "webrank: $domain failed: $($_.Exception.Message)"
    }
    Start-Sleep -Milliseconds 1500
}
Add-Rows 'webrank.csv' $rows -Upsert
