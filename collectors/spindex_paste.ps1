# Turns a copy-paste of https://spindex.net/providers into rows in data/manual/spindex.csv.
# This is manual entry: a person opens the page, selects all, copies, and pastes the text into
# data/manual/spindex-paste.txt. Spindex's terms forbid automated scraping without their permission,
# so nothing here downloads the page. After a successful read the paste file is emptied.
. (Join-Path $PSScriptRoot '../lib/common.ps1')

$paste = Join-Path $DataDir 'manual/spindex-paste.txt'
if (-not (Test-Path $paste)) { return }
$lines = @(Get-Content -Path $paste -Encoding UTF8 | ForEach-Object { $_.Trim() } | Where-Object { $_ })
if ($lines.Count -eq 0) { return }

$day = (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd', $Inv)
$rows = for ($i = 1; $i -lt $lines.Count; $i++) {
    # Provider cards read like: "Hacksaw Gaming" then "278 demos · 7.2M plays"
    $m = [regex]::Match($lines[$i], 'demos\W+([\d.,]+)\s*([KkMm]?)\s*plays')
    if (-not $m.Success) { continue }
    $num = [double]::Parse($m.Groups[1].Value.Replace(',', ''), $Inv)
    switch ($m.Groups[2].Value.ToUpperInvariant()) { 'K' { $num *= 1e3 } 'M' { $num *= 1e6 } }
    New-Row $day 'spindex' 'plays_30d' $lines[$i - 1] $num
}

$rows = @($rows)
if ($rows.Count -eq 0) {
    Write-Warning 'spindex_paste: no "N demos · X plays" lines found; is this a copy of spindex.net/providers?'
    return
}
Add-Rows 'manual/spindex.csv' $rows -Upsert
Set-Content -Path $paste -Value '' -Encoding UTF8
