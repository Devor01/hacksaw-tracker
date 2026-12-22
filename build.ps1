# Rolls every data file up to one value per series per day and writes docs/data.js for the dashboard.
# Kick and Twitch are read every 3 hours. For them every single reading is kept too (rt = minutes since 1970 UTC,
# rv = values), so the dashboard can draw every reading.
. (Join-Path $PSScriptRoot 'lib/common.ps1')

$RawSources = @('kick', 'twitch')
# Saved in data/ but not used by the dashboard, so left out of its file, which would otherwise grow by megabytes a year.
$NotShown = @('spindex|plays_30d', 'spindex|plays_30d_total', 'spindex|game_plays_30d', 'spindex|casinos_tracked')
# Of these the dashboard uses only the first value (for the estimated days before it) and the newest one.
$FirstAndNewest = @('bonushunt|spins_7d', 'bonushunt|spins_30d')
# Twitch readings before this time read the wrong "Slots" category (see config.json twitch._note). They stay in
# data/twitch.csv but are left out here, so no chart shows them.
$twitchFrom = (Get-TrackerConfig).twitch.showFrom
# PowerShell 7 (GitHub's runner) reads a time in config.json as a date, Windows PowerShell 5.1 as text: turn it back
# into text written like the times in the data files, so both compare the same way.
if ($twitchFrom -is [DateTimeOffset]) { $twitchFrom = $twitchFrom.UtcDateTime }
if ($twitchFrom -is [datetime]) { $twitchFrom = $twitchFrom.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ', $Inv) }
$twitchFrom = [string]$twitchFrom
if ($twitchFrom -and $twitchFrom -notmatch '^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$') {
    Write-Warning "build: config twitch.showFrom '$twitchFrom' is not a time like 2026-12-14T16:50:00Z; showing every Twitch reading"
    $twitchFrom = ''
}

$files = @(Get-ChildItem -Path $DataDir -Filter *.csv -File) +
         @(Get-ChildItem -Path (Join-Path $DataDir 'manual') -Filter *.csv -File | Where-Object { $_.Name -ne 'events.csv' })

$agg = @{}
foreach ($f in $files) {
    foreach ($r in (Import-Csv -Path $f.FullName)) {
        if (-not $r.time -or -not $r.value) { continue }
        if ($NotShown -contains "$($r.source)|$($r.metric)") { continue }
        if ($r.source -eq 'twitch' -and $twitchFrom -and [string]::CompareOrdinal($r.time, $twitchFrom) -lt 0) { continue }
        $v = 0.0
        if (-not [double]::TryParse($r.value, [System.Globalization.NumberStyles]::Float, $Inv, [ref]$v)) { continue }
        $day = $r.time.Substring(0, 10)
        $key = "$($r.source)|$($r.metric)|$($r.series)"
        if (-not $agg.ContainsKey($key)) {
            $agg[$key] = @{ source = $r.source; metric = $r.metric; series = $r.series; days = @{}; raw = (New-Object System.Collections.Generic.List[object]) }
        }
        $days = $agg[$key].days
        if ($days.ContainsKey($day)) { $days[$day][0] += $v; $days[$day][1] += 1 } else { $days[$day] = @($v, 1) }
        if ($RawSources -contains $r.source -and $r.time.Length -gt 10) {
            $minute = [int64][math]::Floor([DateTimeOffset]::Parse($r.time, $Inv).ToUnixTimeSeconds() / 60)
            $agg[$key].raw.Add([pscustomobject]@{ t = $minute; v = [math]::Round($v, 2) })
        }
    }
}

$series = foreach ($key in ($agg.Keys | Sort-Object)) {
    $a = $agg[$key]
    $dayList = @($a.days.Keys | Sort-Object)
    if ($dayList.Count -gt 2 -and $FirstAndNewest -contains "$($a.source)|$($a.metric)") { $dayList = @($dayList[0], $dayList[-1]) }
    $points = foreach ($day in $dayList) {
        $sc = $a.days[$day]
        $pt = [ordered]@{ d = $day; v = [math]::Round($sc[0] / $sc[1], 4) }
        if ($sc[1] -gt 1) { $pt.n = $sc[1] }   # readings behind the average; the dashboard skips Kick/Twitch days that are still filling
        $pt
    }
    $s = [ordered]@{ source = $a.source; metric = $a.metric; series = $a.series; points = @($points) }
    if ($a.raw.Count -gt 0) {
        $keep = @($a.raw | Sort-Object t)
        $s.rt = @($keep | ForEach-Object { $_.t })
        $s.rv = @($keep | ForEach-Object { $_.v })
    }
    $s
}

$events = @()
$eventsFile = Join-Path $DataDir 'manual/events.csv'
if (Test-Path $eventsFile) { $events = @(Import-Csv -Path $eventsFile | Sort-Object date) }

$out = [ordered]@{
    generated = Get-UtcStamp
    config    = Get-TrackerConfig
    series    = @($series)
    events    = $events
}
$json = ConvertTo-Json -InputObject $out -Depth 8 -Compress
Set-Content -Path (Join-Path $Root 'docs/data.js') -Value ('window.TRACKER = ' + $json + ';') -Encoding UTF8
Write-Host "built docs/data.js: $(@($series).Count) series, $($events.Count) events"
