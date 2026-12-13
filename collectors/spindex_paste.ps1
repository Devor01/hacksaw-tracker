# Turns a copy-paste from Spindex into rows:
#   - the providers list (https://spindex.net/providers): each provider's 30-day plays -> data/manual/spindex.csv
#   - a provider's own page (e.g. https://spindex.net/providers/hacksaw-gaming): each game's 30-day plays,
#     and, from the "New Releases" view, the release order (1 = newest) -> data/manual/spindex-games.csv
# The text in data/manual/spindex-paste*.txt comes either from a person's copy-paste or from the daily
# Claude task (agent/spindex-daily.md), which reads the pages in the Claude app's own browser. Each computer
# that runs the task has its own paste file (spindex-paste.txt on the PC, spindex-paste-mac.txt on the Mac),
# so two computers never edit the same file. Spindex agreed to automated collection, but its site blocks
# scripts, so nothing here downloads the page. After a successful read a paste file is emptied.
. (Join-Path $PSScriptRoot '../lib/common.ps1')

$day = (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd', $Inv)
$GamesPerPage = 60   # cards per page in a provider's game list

# "7.1M", "358.8K", "1,234", "878" -> a number; anything else -> $null
function ConvertFrom-Count([string]$Text) {
    $m = [regex]::Match($Text.Trim(), '^([\d.,]+)\s*([KkMm]?)$')
    if (-not $m.Success) { return $null }
    $n = [double]::Parse($m.Groups[1].Value.Replace(',', ''), $Inv)
    switch ($m.Groups[2].Value.ToUpperInvariant()) { 'K' { $n *= 1e3 } 'M' { $n *= 1e6 } }
    return $n
}

function Read-SpindexPaste([string]$Path) {
    $lines = @(Get-Content -Path $Path -Encoding UTF8 | ForEach-Object { $_.Trim() } | Where-Object { $_ })
    if ($lines.Count -eq 0) { return }

    # Several pages can be pasted one after another; a provider or game that shows up twice keeps its last value.
    $found = [ordered]@{}
    $blocks = New-Object System.Collections.ArrayList   # one per pasted game list
    $block = $null
    for ($i = 0; $i -lt $lines.Count; $i++) {
        $line = $lines[$i]

        # Providers list. Cards read like: "Hacksaw Gaming" then "278 demos · 7.2M plays".
        # Some browsers copy both onto one line: "Hacksaw Gaming 278 demos · 7.2M plays".
        $m = [regex]::Match($line, '^(.*?)\s*[\d.,]+\s*demos\W+([\d.,]+)\s*([KkMm]?)\s*plays')
        if ($m.Success) {
            $name = $m.Groups[1].Value.Trim()
            if (-not $name) {
                if ($i -eq 0) { continue }
                $name = $lines[$i - 1]
            }
            $num = [double]::Parse($m.Groups[2].Value.Replace(',', ''), $Inv)
            switch ($m.Groups[3].Value.ToUpperInvariant()) { 'K' { $num *= 1e3 } 'M' { $num *= 1e6 } }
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
    $gameRows = @($games.Values) + @($ranks.Values)
    if ($rows.Count -eq 0 -and $gameRows.Count -eq 0) {
        Write-Warning "spindex_paste: nothing recognised in $(Split-Path $Path -Leaf); is this a copy of spindex.net/providers or of a provider's page?"
        return
    }
    if ($rows.Count -gt 0) { Add-Rows 'manual/spindex.csv' $rows -Upsert }
    if ($gameRows.Count -gt 0) { Add-Rows 'manual/spindex-games.csv' $gameRows -Upsert }
    Set-Content -Path $Path -Value '' -Encoding UTF8
}

# One paste file per computer; on the same day, a later file's values replace an earlier one's.
foreach ($file in @(Get-ChildItem -Path (Join-Path $DataDir 'manual') -Filter 'spindex-paste*.txt' -File | Sort-Object Name)) {
    Read-SpindexPaste $file.FullName
}
