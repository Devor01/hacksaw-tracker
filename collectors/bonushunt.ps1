# Money bet on Stake's slots, per UTC day, from bonushunt.gg's public provider analytics.
# Bonushunt reads Stake's own per-game statistics. Its terms allow personal tracking through its API within published
# limits, so this makes one request, and only until yesterday is saved. Each answer holds every day since
# 1 Oct 2026, so a missed day fills itself in on the next run.
# Rows go to data/bonushunt.csv: wagered_usd, bets and ggr_usd (what the house kept) for 'All slots' and for each name
# in config bonushunt.studios. 'Stake Engine' is Bonushunt's sum of every studio that publishes through Stake's Engine.
# A saved day keeps its first values; only the newest saved day is read again, in case it wasn't complete.
. (Join-Path $PSScriptRoot '../lib/common.ps1')

$studios = @((Get-TrackerConfig).bonushunt.studios) | Select-Object -First 4   # the API compares at most 4 at once
$path = Join-Path $DataDir 'bonushunt.csv'
$saved = @{}
if (Test-Path $path) {
    foreach ($r in Import-Csv -Path $path) { if ($r.metric -eq 'wagered_usd' -and $r.series -eq 'All slots') { $saved[$r.time] = $true } }
}
$yesterday = (Get-Date).ToUniversalTime().AddDays(-1).ToString('yyyy-MM-dd', $Inv)
if ($saved.ContainsKey($yesterday)) { Write-Host "  bonushunt: $yesterday already saved"; return }
$newest = $saved.Keys | Sort-Object | Select-Object -Last 1

$query = ($studios | ForEach-Object { 'studio=' + [uri]::EscapeDataString($_) }) -join '&'
$res = Invoke-Json -Uri "https://bonushunt.gg/api/public/provider-analytics/compare?engine=1&$query"
$days = @($res.days | ForEach-Object { ConvertTo-DateKey $_ })
if ($days.Count -eq 0) { throw 'bonushunt: the answer holds no days' }
$sets = @([pscustomobject]@{ provider = 'All slots'; wagered = $res.totals.wagered; bets = $res.totals.bets; ggr = $res.totals.ggr }) + @($res.series)

$rows = foreach ($s in $sets) {
    for ($i = 0; $i -lt $days.Count; $i++) {
        $d = $days[$i]
        if ($saved.ContainsKey($d) -and $d -ne $newest) { continue }
        if ($null -eq $s.wagered[$i]) { continue }
        New-Row $d 'bonushunt' 'wagered_usd' $s.provider ([double]$s.wagered[$i])
        New-Row $d 'bonushunt' 'bets' $s.provider ([double]$s.bets[$i])
        New-Row $d 'bonushunt' 'ggr_usd' $s.provider ([double]$s.ggr[$i])
    }
}
Write-Host "  bonushunt: $($days[0]) to $($days[-1]), $(@($res.series).Count) studios plus all slots"
Add-Rows 'bonushunt.csv' $rows -Upsert
