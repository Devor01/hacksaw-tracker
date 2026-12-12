# Kick viewership for the Slots & Casino category (mostly crypto-casino streaming), split by stream language,
# plus the whole platform as a control. Uses Kick's official public API.
# Needs a Kick developer app: set KICK_CLIENT_ID and KICK_CLIENT_SECRET (GitHub Actions secrets).
. (Join-Path $PSScriptRoot '../lib/common.ps1')

if (-not $env:KICK_CLIENT_ID -or -not $env:KICK_CLIENT_SECRET) {
    Write-Warning 'kick: KICK_CLIENT_ID / KICK_CLIENT_SECRET not set, skipping'
    return
}

$cfg = (Get-TrackerConfig).kick
$token = Invoke-Json -Uri 'https://id.kick.com/oauth/token' -Method POST -Form @{
    grant_type    = 'client_credentials'
    client_id     = $env:KICK_CLIENT_ID
    client_secret = $env:KICK_CLIENT_SECRET
}
$headers = @{ Authorization = "Bearer $($token.access_token)" }
$api = 'https://api.kick.com/public'

$categoryId = $cfg.categoryId
if (-not $categoryId) {
    $found = @((Invoke-Json -Uri "$api/v2/categories?name=$([uri]::EscapeDataString($cfg.categoryName))&limit=100" -Headers $headers).data)
    $exact = @($found | Where-Object { $_.name -eq $cfg.categoryName })
    if ($exact.Count -gt 0) { $found = $exact }
    if ($found.Count -eq 0) { throw "kick: category '$($cfg.categoryName)' not found" }
    $categoryId = $found[0].id
    Write-Host "  using Kick category '$($found[0].name)' (id $categoryId); set categoryId in config.json to skip this lookup"
}

function Get-KickStreams([string]$Filter, [int]$MaxPages) {
    $streams = New-Object System.Collections.Generic.List[object]
    $cursor = $null
    for ($page = 0; $page -lt $MaxPages; $page++) {
        $uri = "$api/v2/livestreams?limit=1000$Filter"
        if ($cursor) { $uri += '&cursor=' + [uri]::EscapeDataString($cursor) }
        $res = Invoke-Json -Uri $uri -Headers $headers
        $data = @($res.data)
        foreach ($s in $data) { $streams.Add($s) }
        $cursor = $res.pagination.next_cursor
        if (-not $cursor -or $data.Count -eq 0) { break }
    }
    , $streams
}

function Get-ViewerSum($Streams) {
    $sum = 0.0
    foreach ($s in $Streams) { $sum += [double]$s.viewer_count }
    $sum
}

$now = Get-UtcStamp
$rows = New-Object System.Collections.Generic.List[object]

$slots = Get-KickStreams "&category_id=$categoryId" $cfg.maxPages
$rows.Add((New-Row $now 'kick' 'viewers' 'slots_casino' (Get-ViewerSum $slots)))
$rows.Add((New-Row $now 'kick' 'live_streams' 'slots_casino' $slots.Count))
$byLanguage = $slots | Group-Object {
    if ($_.language_code) { ([string]$_.language_code).Split('-')[0].ToLowerInvariant() } else { 'unknown' }
}
foreach ($g in $byLanguage) {
    $rows.Add((New-Row $now 'kick' 'viewers_by_language' $g.Name (Get-ViewerSum $g.Group)))
}

$everything = Get-KickStreams '' $cfg.maxPagesPlatform
$rows.Add((New-Row $now 'kick' 'viewers' 'platform_total' (Get-ViewerSum $everything)))
$rows.Add((New-Row $now 'kick' 'live_streams' 'platform_total' $everything.Count))

Add-Rows 'kick.csv' $rows.ToArray()
