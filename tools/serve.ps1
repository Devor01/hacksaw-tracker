# Local preview only: serves docs/ on http://localhost:8080 so the dashboard can load data.js.
# On GitHub Pages this is not needed.
param([int]$Port = 8080)
$dir = [IO.Path]::GetFullPath((Join-Path (Split-Path -Parent $PSScriptRoot) 'docs'))
$types = @{ '.html' = 'text/html; charset=utf-8'; '.js' = 'application/javascript; charset=utf-8'; '.css' = 'text/css'; '.json' = 'application/json' }
$listener = New-Object System.Net.HttpListener
$listener.Prefixes.Add("http://localhost:$Port/")
$listener.Start()
Write-Host "Serving $dir on http://localhost:$Port/"
while ($listener.IsListening) {
    $ctx = $listener.GetContext()
    $rel = [Uri]::UnescapeDataString($ctx.Request.Url.AbsolutePath.TrimStart('/'))
    if (-not $rel) { $rel = 'index.html' }
    $full = [IO.Path]::GetFullPath((Join-Path $dir $rel))
    if ($full.StartsWith($dir) -and (Test-Path -LiteralPath $full -PathType Leaf)) {
        $bytes = [IO.File]::ReadAllBytes($full)
        $type = $types[[IO.Path]::GetExtension($full)]
        $ctx.Response.ContentType = $(if ($type) { $type } else { 'application/octet-stream' })
        $ctx.Response.OutputStream.Write($bytes, 0, $bytes.Length)
    } else {
        $ctx.Response.StatusCode = 404
    }
    $ctx.Response.Close()
}
