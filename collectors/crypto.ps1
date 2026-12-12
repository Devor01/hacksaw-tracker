# Daily crypto prices from CoinGecko's public API (no key needed).
# A control series: crypto-casino activity tends to rise and fall with crypto prices.
. (Join-Path $PSScriptRoot '../lib/common.ps1')

$cfg = (Get-TrackerConfig).crypto
$rows = foreach ($coin in $cfg.coins.PSObject.Properties) {
    $res = Invoke-Json -Uri "https://api.coingecko.com/api/v3/coins/$($coin.Name)/market_chart?vs_currency=usd&days=365&interval=daily"
    foreach ($p in @($res.prices)) {
        $day = [DateTimeOffset]::FromUnixTimeMilliseconds([long]$p[0]).UtcDateTime.ToString('yyyy-MM-dd', $Inv)
        New-Row $day 'coingecko' 'price_usd' $coin.Value ([double]$p[1])
    }
    Start-Sleep -Seconds 2
}
Add-Rows 'crypto.csv' $rows -Upsert
