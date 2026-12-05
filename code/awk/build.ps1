# Package the awk port into hub/awk/bwre-awk-1.0.0.tar.gz and print its sha256.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
Set-Location $root
New-Item -ItemType Directory -Force -Path 'hub/awk' | Out-Null
$out = 'hub/awk/bwre-awk-1.0.0.tar.gz'
if (Test-Path $out) { Remove-Item $out }
tar -czf $out -C code/awk src bwre.cmd bwre.sh README.md entry.json test
if ($LASTEXITCODE -ne 0) { throw "tar failed with $LASTEXITCODE" }
$size = (Get-Item $out).Length
$sha = (Get-FileHash $out -Algorithm SHA256).Hash.ToLower()
Write-Output "$out $size bytes sha256=$sha"
