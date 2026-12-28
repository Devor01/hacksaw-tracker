# A one-time test: can the computers that run this read casinos' own pages? It looks for Hacksaw's games at the casinos in
# tools/casinos/test-sites.csv and saves what their pages showed in data/casinos/checks.csv (tools/casinos/rows.py explains the rows).
# The page doesn't use it. To test again, change the name of the test.
. (Join-Path $PSScriptRoot '../lib/common.ps1')

$test = 'test-1'
$file = 'casinos/checks.csv'
$path = Join-Path $DataDir $file
if (-not $IsLinux) { Write-Host '  skipped: needs Linux'; return }
if ((Test-Path $path) -and (Select-String -Path $path -SimpleMatch "$test|" -Quiet)) { Write-Host "  $test is done"; return }

# A clean environment: the scripts and the browser get no keys. They work in a temporary folder.
$out = Join-Path ([System.IO.Path]::GetTempPath()) 'casino-checks.csv'
& env -i "PATH=$env:PATH" "HOME=$env:HOME" 'LANG=C.UTF-8' bash (Join-Path $Root 'tools/casinos/test.sh') $test $out
New-Item -ItemType Directory -Force -Path (Split-Path -Parent $path) | Out-Null
Add-Rows $file @(Import-Csv -Path $out)
