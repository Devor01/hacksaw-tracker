# Spins per Hacksaw game at Stake, from bonushunt.gg's public provider analytics (the same open API as bonushunt.ps1).
# Bonushunt keeps no day-by-day history per game, only rolling windows: the last 24 hours, 7 days and 30 days. So this
# saves all three for every Hacksaw game once a day, at the first run from $FromHour UTC on, and history builds up from
# the first reading (18 Dec 2026). The page uses the first reading's 7- and 30-day figures for a rough estimate of the
# 30 days before it; nothing estimated is saved here.
#
# Rows go to data/bonushunt-games.csv, dated with the UTC day of the reading:
#   spins_24h, spins_7d, spins_30d    series "Hacksaw Gaming|<game>"   (Bonushunt's "bets")
#   game_release_date                 series "Hacksaw Gaming|<game>"   yyyymmdd, saved once per game
#   read_hour_utc                     series "Hacksaw Gaming"           the hour of the reading, e.g. 6.33 = 06:20 UTC
# The windows are rolling (the 24 hours to the reading, not a calendar day): on 18 Dec 2026 at 14:00 UTC the 24-hour sum
# over every game was 7.18M spins, against 7.03M for the calendar day 17 Dec.
. (Join-Path $PSScriptRoot '../lib/common.ps1')

$FromHour = 6
$Studio = 'Hacksaw Gaming'
$path = Join-Path $DataDir 'bonushunt-games.csv'
$now = (Get-Date).ToUniversalTime()
$today = $now.ToString('yyyy-MM-dd', $Inv)

$saved = @{}; $dated = @{}
if (Test-Path $path) {
    foreach ($r in Import-Csv -Path $path) {
        if ($r.metric -eq 'spins_24h') { $saved[$r.time] = $true }
        if ($r.metric -eq 'game_release_date') { $dated[$r.series] = $true }
    }
}
if ($saved.ContainsKey($today)) { Write-Host "  bonushunt games: today's reading is saved"; return }
if ($now.Hour -lt $FromHour) { Write-Host "  bonushunt games: read once a day from $FromHour`:00 UTC"; return }

$q = 'provider=' + [uri]::EscapeDataString($Studio)
$spins = @{}; $release = @{}
foreach ($w in @('day', 'week', 'month')) {
    # The list comes 100 games a page, sorted by spins; the order can shift between page requests, so a game can show
    # up on two pages and another on none. Each game (by its Stake slug) is kept once, from the first page it is on.
    # If fewer games came back than the list holds, the pages are read again (at most twice) and only the missing ones
    # are added. Starting over each time instead still left a game out now and then (21 Dec 2026: Circle Of Life).
    $seen = @{}; $sum = @{}
    for ($try = 1; $try -le 3; $try++) {
        $offset = 0; $total = $null
        do {
            $res = Invoke-Json -Uri "https://bonushunt.gg/api/public/provider-analytics/games?$q&window=$w&sort=bets&desc=1&offset=$offset&limit=100"
            if ($null -eq $total) { $total = [int]$res.total }
            foreach ($g in @($res.rows)) {
                if ($g.provider -ne $Studio -or $seen.ContainsKey($g.slug)) { continue }
                $seen[$g.slug] = $true
                $sum[$g.name] = [double]($sum[$g.name]) + [double]$g.bets   # two different slugs with one name: both versions count
                if ($g.releasedAt) { $release[$g.name] = ([datetime]$g.releasedAt).ToUniversalTime().ToString('yyyyMMdd', $Inv) }
            }
            $offset += 100
        } while (@($res.rows).Count -eq 100 -and $offset -lt $total)
        if ($seen.Count -ge $total) { break }
        Write-Host "  bonushunt games: $w window gave $($seen.Count) of $total games, reading it again"
    }
    if ($sum.Count -eq 0) { throw "bonushunt games: no games in the $w window" }
    $spins[$w] = $sum
}

$metric = @{ day = 'spins_24h'; week = 'spins_7d'; month = 'spins_30d' }
$rows = @(foreach ($w in @('day', 'week', 'month')) {
    foreach ($n in $spins[$w].Keys) { New-Row $today 'bonushunt' $metric[$w] "$Studio|$n" $spins[$w][$n] }
})
$rows += foreach ($n in $release.Keys) {
    if (-not $dated.ContainsKey("$Studio|$n")) { New-Row $today 'bonushunt' 'game_release_date' "$Studio|$n" ([double]$release[$n]) }
}
$rows += New-Row $today 'bonushunt' 'read_hour_utc' $Studio ([math]::Round($now.Hour + $now.Minute / 60, 2))
Write-Host "  bonushunt games: $($spins['day'].Count) games, $([math]::Round(($spins['day'].Values | Measure-Object -Sum).Sum)) spins in the last 24 hours"
Add-Rows 'bonushunt-games.csv' $rows -Upsert
