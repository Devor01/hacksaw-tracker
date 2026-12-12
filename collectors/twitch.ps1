# Twitch viewership for its slots categories. Twitch only allows gambling streams from licensed sites,
# so this is a rough "licensed side" counterpart to Kick.
# Needs a Twitch developer app: set TWITCH_CLIENT_ID and TWITCH_CLIENT_SECRET (GitHub Actions secrets).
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
$query = ($cfg.games | ForEach-Object { 'name=' + [uri]::EscapeDataString($_) }) -join '&'
$games = @((Invoke-Json -Uri "https://api.twitch.tv/helix/games?$query" -Headers $headers).data)

$now = Get-UtcStamp
$rows = foreach ($game in $games) {
    $viewers = 0.0
    $count = 0
    $cursor = $null
    for ($page = 0; $page -lt $cfg.maxPages; $page++) {
        $uri = "https://api.twitch.tv/helix/streams?game_id=$($game.id)&first=100"
        if ($cursor) { $uri += "&after=$cursor" }
        $res = Invoke-Json -Uri $uri -Headers $headers
        foreach ($s in @($res.data)) { $viewers += [double]$s.viewer_count; $count++ }
        $cursor = $res.pagination.cursor
        if (-not $cursor -or @($res.data).Count -eq 0) { break }
    }
    New-Row $now 'twitch' 'viewers' $game.name $viewers
    New-Row $now 'twitch' 'live_streams' $game.name $count
}
Add-Rows 'twitch.csv' $rows
