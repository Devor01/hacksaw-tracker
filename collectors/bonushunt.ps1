# Money bet on Stake's slots, per UTC day, from bonushunt.gg's public provider analytics.
# Bonushunt reads Stake's own per-game statistics. Its terms allow personal tracking through its API within published
# limits, so this makes one request a day, and none while every finished day is saved. Each answer holds every day
# since 1 Oct 2026, so a missed day fills itself in on the next request.
# Rows go to data/bonushunt.csv: wagered_usd, bets and ggr_usd (what the house kept) for 'All slots' and for each name
# in config bonushunt.studios. 'Stake Engine' is Bonushunt's sum of every studio that publishes through Stake's Engine.
#
# Bonushunt fills a UTC day in over several hours after it ends. Read 2 hours after its end, 14 Dec 2026 held under
# 1% of its bets; 13 Dec, read 15 hours after its end, was complete, and read the same again later. So:
# - a day is saved only once it ended $LagHours ago;
# - each request reads the newest $Reread saved days again, in case they grew; older saved days keep their values;
# - a saved day with under a quarter of the usual bets (the median of the 7 saved days before it) was cut short: it
#   is read again on the next run, whatever the time.
. (Join-Path $PSScriptRoot '../lib/common.ps1')

$LagHours = 15
$Reread = 3

$studios = @((Get-TrackerConfig).bonushunt.studios) | Select-Object -First 4   # the API compares at most 4 at once
$path = Join-Path $DataDir 'bonushunt.csv'
$bets = @{}   # saved day -> bets on all slots that day
if (Test-Path $path) {
    foreach ($r in Import-Csv -Path $path) {
        if ($r.metric -eq 'bets' -and $r.series -eq 'All slots') { $bets[$r.time] = [double]::Parse($r.value, $Inv) }
    }
}
$savedDays = @($bets.Keys | Sort-Object)
$recent = @($savedDays | Select-Object -Last $Reread)

function Test-CutShort([int]$Index) {
    if ($Index -lt 3) { return $false }
    $before = @($savedDays[([math]::Max(0, $Index - 7))..($Index - 1)] | ForEach-Object { $bets[$_] } | Sort-Object)
    return $bets[$savedDays[$Index]] -lt 0.25 * $before[[int][math]::Floor($before.Count / 2)]
}
$short = @(for ($i = [math]::Max(0, $savedDays.Count - $Reread); $i -lt $savedDays.Count; $i++) { if (Test-CutShort $i) { $savedDays[$i] } })

# The newest day that ended at least $LagHours ago.
$ready = (Get-Date).ToUniversalTime().AddHours(-$LagHours).AddDays(-1).ToString('yyyy-MM-dd', $Inv)
if ($bets.ContainsKey($ready) -and $short.Count -eq 0) {
    Write-Host "  bonushunt: saved up to $ready; a day is read once it ended $LagHours hours ago"
    return
}
if ($short.Count) { Write-Host "  bonushunt: reading $($short -join ', ') again: saved before Bonushunt had all of it" }

$query = ($studios | ForEach-Object { 'studio=' + [uri]::EscapeDataString($_) }) -join '&'
$res = Invoke-Json -Uri "https://bonushunt.gg/api/public/provider-analytics/compare?engine=1&$query"
$days = @($res.days | ForEach-Object { ConvertTo-DateKey $_ })
if ($days.Count -eq 0) { throw 'bonushunt: the answer holds no days' }
$sets = @([pscustomobject]@{ provider = 'All slots'; wagered = $res.totals.wagered; bets = $res.totals.bets; ggr = $res.totals.ggr }) + @($res.series)

$rows = foreach ($s in $sets) {
    for ($i = 0; $i -lt $days.Count; $i++) {
        $d = $days[$i]
        if ($bets.ContainsKey($d)) { if ($recent -notcontains $d) { continue } }    # older saved days keep their values
        elseif ([string]::CompareOrdinal($d, $ready) -gt 0) { continue }           # not over long enough to be complete
        if ($null -eq $s.wagered[$i]) { continue }
        New-Row $d 'bonushunt' 'wagered_usd' $s.provider ([double]$s.wagered[$i])
        New-Row $d 'bonushunt' 'bets' $s.provider ([double]$s.bets[$i])
        New-Row $d 'bonushunt' 'ggr_usd' $s.provider ([double]$s.ggr[$i])
    }
}
Write-Host "  bonushunt: $($days[0]) to $($days[-1]), $(@($res.series).Count) studios plus all slots; saved up to $ready"
Add-Rows 'bonushunt.csv' $rows -Upsert
