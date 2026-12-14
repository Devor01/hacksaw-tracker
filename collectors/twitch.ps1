# Twitch viewership for its slots categories. Twitch only allows gambling streams from licensed sites,
# so this is a rough "licensed side" counterpart to Kick.
# Needs a Twitch developer app: set TWITCH_CLIENT_ID and TWITCH_CLIENT_SECRET (GitHub Actions secrets).
# Categories are read by Twitch's fixed id (config.json twitch.categories), never by name: until 14 Dec 2026 a lookup
# by the name "Slots" returned a near-empty category instead of the real one (id 498566), so the readings saved
# before twitch.showFrom count Slots wrong. They stay in data/twitch.csv; build.ps1 leaves them out of the dashboard.
. (Join-Path $PSScriptRoot '../lib/common.ps1')

if (-not $env:TWITCH_CLIENT_ID -or -not $env:TWITCH_CLIENT_SECRET) {
    Write-Warning 'twitch: TWITCH_CLIENT_ID / TWITCH_CLIENT_SECRET not set, skipping'
    return
}

$cfg = (Get-TrackerConfig).twitch
$token = Invoke-Json -Uri 'https://id.twitch.tv/oauth2/token' -Method POST -Form @{
    client_id     = $env:TWITCH_CLIENT_ID
    client_secret = $env:TWITCH_CLIENT_SECRET
    grant_type    = 'client_credentials'
}
$headers = @{ 'Client-Id' = $env:TWITCH_CLIENT_ID; Authorization = "Bearer $($token.access_token)" }

# Our name for each category (the series name in twitch.csv) and Twitch's id for it.
$wanted = @($cfg.categories.PSObject.Properties | ForEach-Object { [pscustomobject]@{ name = $_.Name; id = [string]$_.Value } })
# Check that each id still exists and log Twitch's own name for it, so a renamed or merged category shows in the log.
# A category Twitch no longer knows is skipped rather than saved as 0 viewers.
$query = ($wanted | ForEach-Object { 'id=' + $_.id }) -join '&'
$known = @{}
foreach ($g in @((Invoke-Json -Uri "https://api.twitch.tv/helix/games?$query" -Headers $headers).data)) { $known[[string]$g.id] = [string]$g.name }

$now = Get-UtcStamp
$rows = foreach ($c in $wanted) {
    if (-not $known.ContainsKey($c.id)) { Write-Warning "twitch: Twitch has no category with id $($c.id) ($($c.name)); not saved"; continue }
    Write-Host "  $($c.name): id $($c.id), which Twitch calls '$($known[$c.id])'"
    $viewers = 0.0
    $count = 0
    $cursor = $null
    for ($page = 0; $page -lt $cfg.maxPages; $page++) {
        $uri = "https://api.twitch.tv/helix/streams?game_id=$($c.id)&first=100"
        if ($cursor) { $uri += "&after=$cursor" }
        $res = Invoke-Json -Uri $uri -Headers $headers
        foreach ($s in @($res.data)) { $viewers += [double]$s.viewer_count; $count++ }
        $cursor = $res.pagination.cursor
        if (-not $cursor -or @($res.data).Count -eq 0) { break }
    }
    New-Row $now 'twitch' 'viewers' $c.name $viewers
    New-Row $now 'twitch' 'live_streams' $c.name $count
}
Add-Rows 'twitch.csv' $rows
