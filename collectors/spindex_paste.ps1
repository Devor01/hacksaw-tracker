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
# Several pages can be pasted one after another; a provider that shows up twice keeps its last value.
$found = [ordered]@{}
for ($i = 0; $i -lt $lines.Count; $i++) {
    # Provider cards read like: "Hacksaw Gaming" then "278 demos · 7.2M plays".
    # Some browsers copy both onto one line: "Hacksaw Gaming 278 demos · 7.2M plays".
    $m = [regex]::Match($lines[$i], '^(.*?)\s*[\d.,]+\s*demos\W+([\d.,]+)\s*([KkMm]?)\s*plays')
    if (-not $m.Success) { continue }
    $name = $m.Groups[1].Value.Trim()
    if (-not $name) {
        if ($i -eq 0) { continue }
        $name = $lines[$i - 1]
    }
    $num = [double]::Parse($m.Groups[2].Value.Replace(',', ''), $Inv)
    switch ($m.Groups[3].Value.ToUpperInvariant()) { 'K' { $num *= 1e3 } 'M' { $num *= 1e6 } }
    $found[$name] = New-Row $day 'spindex' 'plays_30d' $name $num
}

$rows = @($found.Values)
if ($rows.Count -eq 0) {
    Write-Warning 'spindex_paste: no "N demos · X plays" lines found; is this a copy of spindex.net/providers?'
    return
}
Add-Rows 'manual/spindex.csv' $rows -Upsert
Set-Content -Path $paste -Value '' -Encoding UTF8
