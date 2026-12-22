# Plays per single day at the casinos Spindex covers, worked out from its exact 30-day totals.
# Spindex's lists only show 30-day totals; a day-by-day chart exists on each game's own page. Those charts were read
# once (21 Dec 2026, data/manual/spindex-charts/), which gave data/manual/spindex-daily.csv its first 30 days. From then on
# no chart is needed: a reading on UTC day D covers the 30 full days D-30 to D-1, and 29 of them are already known, so
#     plays on D-1 = the 30-day total read on D - the 29 days before it.
# Rows (dated with the day the plays happened, not the day of the reading):
#   plays_day        series "<studio>" or "All studios"
#   game_plays_day   series "Hacksaw Gaming|<game>"
#   split_day        series "All studios" or "Hacksaw Gaming games", value 1: that day's plays are an even split. When a
#                    day's reading is missed, the next one only gives the missed days' sum.
# "All studios" is Spindex's whole site. Days up to the first reading of the charts: games under 300 plays a month and
# studios outside the 200 largest had no usable chart, and follow the pattern of the games that did.
# Runs after spindex_paste (collectors run in name order).
. (Join-Path $PSScriptRoot '../lib/common.ps1')

$First = '2026-12-21'   # the first exact reading (the rounded ones before it are in data/archive)
$All = 'All studios'
$file = 'manual/spindex-daily.csv'
$path = Join-Path $DataDir $file
if (-not (Test-Path $path)) { Write-Host '  spindex per day: no first 30 days yet'; return }

# metric|series -> day -> plays
$days = @{}
$split = @{}
foreach ($r in Import-Csv -Path $path) {
    if ($r.metric -eq 'split_day') { $split["$($r.time)|$($r.series)"] = $true; continue }
    $k = "$($r.metric)|$($r.series)"
    if (-not $days.ContainsKey($k)) { $days[$k] = @{} }
    $days[$k][$r.time] = [double]::Parse($r.value, $Inv)
}
$allKey = "plays_day|$All"

# reading day -> metric|series -> 30-day total
$totals = @{}
function Add-Total([string]$Time, [string]$Key, [string]$Value) {
    if ([string]::CompareOrdinal($Time, $First) -lt 0) { return }
    if (-not $totals.ContainsKey($Time)) { $totals[$Time] = @{} }
    $totals[$Time][$Key] = [double]::Parse($Value, $Inv)
}
foreach ($r in Import-Csv -Path (Join-Path $DataDir 'manual/spindex.csv')) {
    if ($r.metric -eq 'plays_30d') { Add-Total $r.time "plays_day|$($r.series)" $r.value }
    if ($r.metric -eq 'plays_30d_total') { Add-Total $r.time $allKey $r.value }
}
foreach ($r in Import-Csv -Path (Join-Path $DataDir 'manual/spindex-games.csv')) {
    if ($r.metric -eq 'game_plays_30d') { Add-Total $r.time "game_plays_day|$($r.series)" $r.value }
}

# The first day each series has. Days before it (a game that wasn't out yet) are 0, not missing.
$begin = @{}
foreach ($k in $days.Keys) { $begin[$k] = @($days[$k].Keys | Sort-Object)[0] }

$rows = New-Object System.Collections.Generic.List[object]
$previous = $null
foreach ($read in @($totals.Keys | Sort-Object | Select-Object -Last 40)) {
    $t = $totals[$read]
    if (-not $t.ContainsKey($allKey)) { Write-Warning "spindex per day: the reading of $read has no total, so it was left out"; continue }
    if ($previous -and $t[$allKey] -eq $totals[$previous][$allKey]) {
        Write-Warning "spindex per day: Spindex had not updated yet on $read (same total as $previous)"; continue
    }
    $previous = $read
    $d = [datetime]::ParseExact($read, 'yyyy-MM-dd', $Inv)
    $window = @(for ($i = 30; $i -ge 1; $i--) { $d.AddDays(-$i).ToString('yyyy-MM-dd', $Inv) })
    # Days without a site total yet: normally just the last one. More when readings were missed.
    $open = @($window | Where-Object { -not $days[$allKey].ContainsKey($_) })
    if ($open.Count -gt 28) { Write-Warning 'spindex per day: over four weeks without a reading; the game charts have to be read again'; continue }
    $made = 0
    foreach ($k in @($t.Keys)) {
        $metric, $series = $k.Split('|', 2)
        if ($days.ContainsKey($k)) {
            $todo = @(foreach ($x in $window) { if (-not $days[$k].ContainsKey($x) -and [string]::CompareOrdinal($x, $begin[$k]) -gt 0) { $x } })
        } else {
            if ($metric -eq 'plays_day') { continue }        # a studio without its first 30 days can't be worked out
            $todo = $open                                    # a new game: no plays before
            if ($todo.Count -gt 0) { $days[$k] = @{}; $begin[$k] = $todo[0] }
        }
        if ($todo.Count -eq 0) { continue }
        $known = 0.0
        foreach ($x in $window) { if ($days[$k].ContainsKey($x)) { $known += $days[$k][$x] } }
        $left = $t[$k] - $known
        if ($left -lt -200 -and $left -lt -0.02 * $t[$k]) { Write-Warning "spindex per day: $series on $($todo[-1]) comes out at $([math]::Round($left)); saved as 0" }
        $each = [math]::Round([math]::Max(0, $left) / $todo.Count, 1)
        foreach ($x in $todo) {
            $days[$k][$x] = $each
            $rows.Add((New-Row $x 'spindex' $metric $series $each))
            # A day that shares an even split is marked, for the studios and for the games apart.
            $of = if ($metric -eq 'plays_day') { $All } else { 'Hacksaw Gaming games' }
            if ($todo.Count -gt 1 -and -not $split.ContainsKey("$x|$of")) { $split["$x|$of"] = $true; $rows.Add((New-Row $x 'spindex' 'split_day' $of 1)) }
        }
        $made++
    }
    if ($made -gt 0) { Write-Host "  spindex per day: $(if ($open.Count) { $open -join ', ' } else { 'games caught up' }) from the reading of $read, $made studios and games" }
}
if ($rows.Count -gt 0) { Add-Rows $file $rows.ToArray() -Upsert } else { Write-Host '  spindex per day: nothing new' }
