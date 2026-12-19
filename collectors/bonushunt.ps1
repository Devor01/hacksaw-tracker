# Money bet on Stake's slots, per UTC day, from bonushunt.gg's public provider analytics.
# Bonushunt reads Stake's own per-game statistics. Its terms allow personal tracking through its API within published
# limits, so this makes one request a day, and none while every finished day is saved. Each answer holds every day
# since 1 Oct 2026, so a missed day fills itself in on the next request.
# Rows go to data/bonushunt.csv: wagered_usd, bets and ggr_usd (what the house kept) for 'All slots' and for each name
# in config bonushunt.studios. 'Stake Engine' is Bonushunt's sum of every studio that publishes through Stake's Engine.
# The API compares at most 4 studios at once, so the list is read in batches of 4 (11 studios: 3 requests a day).
# A studio newly added to the config gets every day the answer holds (from 1 Oct 2026) on the next run.
#
# Bonushunt fills a UTC day in over several hours after it ends. Read 2 hours after its end, 14 Dec 2026 held under
# 1% of its bets; 13 Dec, read 15 hours after its end, was complete, and read the same again later.
# A test reading it all day long (tools/bonushunt_fill_test.py) saw 16, 17 and 18 Dec 2026 last change 3.7, 4.9 and
# 3.7 hours after their end, so the wait went from 15 to 8 hours on 19 Dec. So:
# - a day is saved only once it ended $LagHours ago;
# - each request reads the newest $Reread saved days again, in case they grew; older saved days keep their values;
# - a saved day with under a quarter of the usual bets (the median of the 7 saved days before it) was cut short: it
#   is read again on the next run, whatever the time.
. (Join-Path $PSScriptRoot '../lib/common.ps1')

$LagHours = 8
$Reread = 3

$studios = @((Get-TrackerConfig).bonushunt.studios)
$path = Join-Path $DataDir 'bonushunt.csv'
$bets = @{}   # saved day -> bets on all slots that day
$have = @{}   # series -> set of days saved for it
if (Test-Path $path) {
    foreach ($r in Import-Csv -Path $path) {
        if ($r.metric -ne 'bets') { continue }
        if ($r.series -eq 'All slots') { $bets[$r.time] = [double]::Parse($r.value, $Inv) }
        if (-not $have.ContainsKey($r.series)) { $have[$r.series] = New-Object 'System.Collections.Generic.HashSet[string]' }
        [void]$have[$r.series].Add($r.time)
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
# A studio with nothing saved yet (newly added to the config) needs a request too. Only that: a studio with no play on
# some day has no row for it, and that must not cause a request on every run.
$missing = @($studios | Where-Object { -not $have.ContainsKey($_) })
if ($bets.ContainsKey($ready) -and $short.Count -eq 0 -and $missing.Count -eq 0) {
    Write-Host "  bonushunt: saved up to $ready; a day is read once it ended $LagHours hours ago"
    return
}
if ($short.Count) { Write-Host "  bonushunt: reading $($short -join ', ') again: saved before Bonushunt had all of it" }
if ($missing.Count) { Write-Host "  bonushunt: filling in days for $($missing -join ', ')" }

$sets = @(); $days = $null
for ($b = 0; $b -lt $studios.Count; $b += 4) {
    $batch = @($studios[$b..([math]::Min($b + 3, $studios.Count - 1))])
    $query = ($batch | ForEach-Object { 'studio=' + [uri]::EscapeDataString($_) }) -join '&'
    $res = Invoke-Json -Uri "https://bonushunt.gg/api/public/provider-analytics/compare?engine=1&$query"
    $d = @($res.days | ForEach-Object { ConvertTo-DateKey $_ })
    if ($d.Count -eq 0) { throw 'bonushunt: the answer holds no days' }
    if ($null -eq $days) {
        $days = $d
        $sets += [pscustomobject]@{ provider = 'All slots'; wagered = $res.totals.wagered; bets = $res.totals.bets; ggr = $res.totals.ggr }
    } elseif (($d -join ',') -ne ($days -join ',')) { throw 'bonushunt: the batches cover different days' }
    foreach ($n in $batch) {
        $s = @($res.series | Where-Object { $_.provider -eq $n })
        if ($s.Count -ne 1) { throw "bonushunt: no series for '$n' (check the name in config bonushunt.studios)" }
        $sets += $s[0]
    }
}

$rows = foreach ($s in $sets) {
    for ($i = 0; $i -lt $days.Count; $i++) {
        $d = $days[$i]
        $saved = $have.ContainsKey($s.provider) -and $have[$s.provider].Contains($d)
        if ($saved) { if ($recent -notcontains $d) { continue } }                  # older saved days keep their values
        elseif ([string]::CompareOrdinal($d, $ready) -gt 0) { continue }           # not over long enough to be complete
        if ($null -eq $s.wagered[$i]) { continue }
        New-Row $d 'bonushunt' 'wagered_usd' $s.provider ([double]$s.wagered[$i])
        New-Row $d 'bonushunt' 'bets' $s.provider ([double]$s.bets[$i])
        New-Row $d 'bonushunt' 'ggr_usd' $s.provider ([double]$s.ggr[$i])
    }
}
Write-Host "  bonushunt: $($days[0]) to $($days[-1]), $($sets.Count - 1) studios plus all slots; saved up to $ready"
Add-Rows 'bonushunt.csv' $rows -Upsert
