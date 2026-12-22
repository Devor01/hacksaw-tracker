# Turns a copy-paste from Spindex into rows:
#   - the providers list (https://spindex.net/providers): each provider's 30-day plays -> data/manual/spindex.csv
#   - a provider's own page (e.g. https://spindex.net/providers/hacksaw-gaming): each game's 30-day plays,
#     and, from the "New Releases" view, the release order (1 = newest) -> data/manual/spindex-games.csv
#   - release dates read from the games' own pages, one line each:
#     "RELEASED | Hacksaw Gaming | Throne of Gold: Hold & Win | Dec 22, 2026" (or "none" when the page shows no date)
#     -> data/manual/spindex-games.csv, metric game_release_date, value yyyymmdd (0 = the page shows none)
#   - how many casinos Spindex covers, from the page of Hacksaw's most played game: "CASINOS LISTED | 17"
#     -> data/manual/spindex.csv, metric casinos_listed, series Spindex. When Spindex adds a casino its play counts
#     jump for every studio at once; this is how the dashboard tells that apart from real growth. Readings up to
#     22 Dec 2026 have "CASINOS | 9", the out-of-date count on its methodology page, kept apart as casinos_tracked.
#   - the plays of every studio on Spindex together, from the daily task: "TOTAL | 760 | 42020988" (studios, plays)
#     -> data/manual/spindex.csv, metric plays_30d_total, series "All studios"
#   - a new game's plays per day, read from the chart on its own page: "DAY | Hacksaw Gaming | Le Bandit | 2026-12-22 | 15042.3"
#     -> data/manual/spindex-daily.csv, metric game_plays_day (spindex_per_day.ps1 works out all other daily plays)
# Lines starting with "ALL |" (every studio with its exact plays) are only kept in the raw copy.
# Before its rows are saved, the paste's text is copied unchanged into data/manual/spindex-raw/, which only ever
# gains files: every reading stays on record as it was read, so it can be read again if a parser bug turns up.
# The text in data/manual/spindex-paste*.txt comes either from a person's copy-paste or from the daily
# Claude task (agent/spindex-daily.md), which reads the pages in the Claude app's own browser. Each computer
# that runs the task has its own paste file (spindex-paste.txt on the PC, spindex-paste-mac.txt on the Mac),
# so two computers never edit the same file. Spindex agreed to automated collection, but its site blocks
# scripts, so nothing here downloads the page. After a successful read a paste file is emptied.
. (Join-Path $PSScriptRoot '../lib/common.ps1')

$day = (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd', $Inv)
$GamesPerPage = 60   # cards per page in a provider's game list

# "7.1M", "358.8K", "1,234", "878" -> the number it stands for; anything else -> $null. Worked out in exact decimal
# arithmetic, so 64.9K is 64900 rather than 64900.00000000001, and nothing is rounded: any decimals shown are kept.
function ConvertFrom-Count([string]$Text) {
    $m = [regex]::Match($Text.Trim(), '^([\d.,]+)\s*([KkMm]?)$')
    if (-not $m.Success) { return $null }
    $n = [decimal]::Parse($m.Groups[1].Value.Replace(',', ''), $Inv)
    switch ($m.Groups[2].Value.ToUpperInvariant()) { 'K' { $n *= 1000 } 'M' { $n *= 1000000 } }
    return [double]$n
}

function Read-SpindexPaste([string]$Path) {
    $lines = @(Get-Content -Path $Path -Encoding UTF8 | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    if ($lines.Count -eq 0) { return }

    # Several pages can be pasted one after another; a provider or game that shows up twice keeps its last value.
    $found = [ordered]@{}
    $releases = [ordered]@{}
    $casinos = $null
    $total = $null
    $gameDays = [ordered]@{}
    $blocks = New-Object System.Collections.ArrayList   # one per pasted game list
    $block = $null
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $line = $lines[$i]

        # How many casinos Spindex covers: "CASINOS LISTED | 17" (or, in older readings, "CASINOS | 9").
        $cas = [regex]::Match($line, '^CASINOS( LISTED)?\s*\|\s*([\d,]+)\s*$', 'IgnoreCase')
        if ($cas.Success) {
            $casinoMetric = if ($cas.Groups[1].Success) { 'casinos_listed' } else { 'casinos_tracked' }
            $casinos = New-Row $day 'spindex' $casinoMetric 'Spindex' (ConvertFrom-Count $cas.Groups[2].Value)
            continue
        }

        # All studios together: "TOTAL | 760 | 42020988".
        $tot = [regex]::Match($line, '^TOTAL\s*\|\s*\d+\s*\|\s*(\d+)\s*$')
        if ($tot.Success) {
            $total = New-Row $day 'spindex' 'plays_30d_total' 'All studios' ([double]::Parse($tot.Groups[1].Value, $Inv))
            continue
        }

        # A game's plays on one day: "DAY | Hacksaw Gaming | Le Bandit | 2026-12-22 | 15042.3".
        $dp = [regex]::Match($line, '^DAY\s*\|\s*(.+?)\s*\|\s*(.+?)\s*\|\s*(\d{4}-\d\d-\d\d)\s*\|\s*([\d.]+)\s*$')
        if ($dp.Success) {
            $key = "$($dp.Groups[1].Value)|$($dp.Groups[2].Value)"
            $gameDays["$key|$($dp.Groups[3].Value)"] = New-Row $dp.Groups[3].Value 'spindex' 'game_plays_day' $key ([double]::Parse($dp.Groups[4].Value, $Inv))
            continue
        }
        if ($line -match '^ALL \|') { continue }

        # A release date from a game's own page: "RELEASED | Hacksaw Gaming | Throne of Gold: Hold & Win | Dec 22, 2026".
        $rel = [regex]::Match($line, '^RELEASED\s*\|\s*(.+?)\s*\|\s*(.+?)\s*\|\s*(.+?)\s*$', 'IgnoreCase')
        if ($rel.Success) {
            $when = $rel.Groups[3].Value
            $date = [datetime]::MinValue
            $value = $null
            # Spindex writes "Dec 22, 2026"; "Sept 5, 2026", "December 22, 2026", "22 Dec 2026" and "2026-12-22" are read too.
            $formats = [string[]]@('MMM d, yyyy', 'MMMM d, yyyy', 'd MMM yyyy', 'd MMMM yyyy', 'yyyy-MM-dd')
            if ($when -match '^none$') { $value = 0 }
            elseif ([datetime]::TryParseExact(($when -replace '\bSept\b', 'Sep'), $formats, $Inv,
                    [Globalization.DateTimeStyles]::None, [ref]$date)) { $value = [double]$date.ToString('yyyyMMdd', $Inv) }
            if ($null -eq $value) { Write-Warning "spindex_paste: can't read the release date '$when' of $($rel.Groups[2].Value)"; continue }
            $key = "$($rel.Groups[1].Value)|$($rel.Groups[2].Value)"
            $releases[$key] = New-Row $day 'spindex' 'game_release_date' $key $value
            continue
        }

        # Providers list. Cards read like: "Hacksaw Gaming" then "278 demos · 7.2M plays".
        # Some browsers copy both onto one line: "Hacksaw Gaming 278 demos · 7.2M plays".
        $m = [regex]::Match($line, '^(.*?)\s*[\d.,]+\s*demos\W+([\d.,]+)\s*([KkMm]?)\s*plays')
        if ($m.Success) {
            $name = $m.Groups[1].Value.Trim()
            if (-not $name) {
                if ($i -eq 0) { continue }
                $name = $lines[$i - 1]
            }
            $num = ConvertFrom-Count ($m.Groups[2].Value + $m.Groups[3].Value)
            $found[$name] = New-Row $day 'spindex' 'plays_30d' $name $num
            continue
        }

        # A provider's game list starts with "All Hacksaw Gaming Games" and ends with "Page 1 of 5".
        $g = [regex]::Match($line, '^All (.+) Games$')
        if ($g.Success) {
            $block = @{ provider = $g.Groups[1].Value.Trim(); page = 1; cards = (New-Object System.Collections.ArrayList) }
            [void]$blocks.Add($block)
            continue
        }
        if (-not $block) { continue }
        $p = [regex]::Match($line, '^Page (\d+) of \d+$')
        if ($p.Success) { $block.page = [int]$p.Groups[1].Value; $block = $null; continue }

        # Game cards read like: "Demo", "Le Bandit", "312.9K", "30-DAY PLAYS", "5,186x", "TOP HIT",
        # or all on one line: "Demo Le Bandit 312.9K 30-DAY PLAYS 5,186x TOP HIT".
        if ($line -match '^30-day plays$') {
            if ($i -lt 2) { continue }
            $num = ConvertFrom-Count $lines[$i - 1]
            $name = $lines[$i - 2]
            if ($null -ne $num -and $name -and $name -ne 'Demo') { [void]$block.cards.Add([pscustomobject]@{ n = $name; v = $num }) }
            continue
        }
        $c = [regex]::Match($line, '^(?:Demo\s+)?(.+?)\s+([\d.,]+\s*[KkMm]?)\s+30-day plays', 'IgnoreCase')
        if ($c.Success) {
            $num = ConvertFrom-Count ($c.Groups[2].Value -replace '\s', '')
            if ($null -ne $num) { [void]$block.cards.Add([pscustomobject]@{ n = $c.Groups[1].Value.Trim(); v = $num }) }
        }
    }

    $games = [ordered]@{}
    $ranks = [ordered]@{}
    foreach ($b in $blocks) {
        # "Most Played" lists games in play order; "New Releases" doesn't, and its order (newest first) is kept as a rank.
        $byPlays = $true
        for ($k = 1; $k -lt $b.cards.Count; $k++) { if ($b.cards[$k].v -gt $b.cards[$k - 1].v) { $byPlays = $false; break } }
        for ($k = 0; $k -lt $b.cards.Count; $k++) {
            $card = $b.cards[$k]
            $key = "$($b.provider)|$($card.n)"
            $games[$key] = New-Row $day 'spindex' 'game_plays_30d' $key $card.v
            if (-not $byPlays) { $ranks[$key] = New-Row $day 'spindex' 'game_new_rank' $key (($b.page - 1) * $GamesPerPage + $k + 1) }
        }
    }

    $rows = @($found.Values)
    if ($casinos) { $rows += $casinos }
    if ($total) { $rows += $total }
    $gameRows = @($games.Values) + @($ranks.Values) + @($releases.Values)
    if ($rows.Count -eq 0 -and $gameRows.Count -eq 0) {
        Write-Warning "spindex_paste: nothing recognised in $(Split-Path $Path -Leaf); is this a copy of spindex.net/providers or of a provider's page?"
        return
    }

    # Keep the text exactly as it was read, for good, before anything else happens to it.
    $rawDir = Join-Path $DataDir 'manual/spindex-raw'
    if (-not (Test-Path $rawDir)) { New-Item -ItemType Directory -Path $rawDir | Out-Null }
    $stamp = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHHmmssZ', $Inv)
    Copy-Item -Path $Path -Destination (Join-Path $rawDir "$stamp-$([IO.Path]::GetFileNameWithoutExtension($Path)).txt")

    # Add-Rows reads each file back and throws if a row didn't land; then the paste is not emptied and is read again next run.
    if ($rows.Count -gt 0) { Add-Rows 'manual/spindex.csv' $rows -Upsert }
    if ($gameRows.Count -gt 0) { Add-Rows 'manual/spindex-games.csv' $gameRows -Upsert }
    if ($gameDays.Count -gt 0) { Add-Rows 'manual/spindex-daily.csv' @($gameDays.Values) -Upsert }
    $casinoText = if ($casinos) { "$($casinos.value) casinos" } else { 'no casino count' }
    Write-Host "  $(Split-Path $Path -Leaf): $($found.Count) providers, $($games.Count) games, $($ranks.Count) release ranks, $($releases.Count) release dates, $casinoText"
    Set-Content -Path $Path -Value '' -Encoding UTF8
}

# One paste file per computer; on the same day, a later file's values replace an earlier one's.
foreach ($file in @(Get-ChildItem -Path (Join-Path $DataDir 'manual') -Filter 'spindex-paste*.txt' -File | Sort-Object Name)) {
    Read-SpindexPaste $file.FullName
}
