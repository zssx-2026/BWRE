# Build the BWRE Java artifact: hub/java/bwre.jar (javac 25, --release 17 bytecode)
# Pure ASCII on purpose so PowerShell 5.1 needs no BOM.
$ErrorActionPreference = 'Stop'
$here = $PSScriptRoot
$root = (Resolve-Path (Join-Path $here '..\..')).Path
$src  = Join-Path $here 'src'
$buildDir = Join-Path $here 'build'
$out  = Join-Path $buildDir 'classes'
$hub  = Join-Path $root 'hub\java'
$jar  = Join-Path $hub 'bwre.jar'

if (Test-Path $buildDir) { Remove-Item $buildDir -Recurse -Force }
New-Item -ItemType Directory -Force -Path $out | Out-Null
New-Item -ItemType Directory -Force -Path $hub | Out-Null

$files = Get-ChildItem -Path $src -Recurse -Filter *.java | ForEach-Object { $_.FullName }
& javac -encoding UTF-8 --release 17 -Xlint:all -d $out $files
if ($LASTEXITCODE -ne 0) { throw "javac failed: exit $LASTEXITCODE" }

& jar --create --file $jar --main-class bwre.Main -C $out .
if ($LASTEXITCODE -ne 0) { throw "jar failed: exit $LASTEXITCODE" }

$item = Get-Item $jar
$sha = (Get-FileHash $jar -Algorithm SHA256).Hash.ToLower()
Write-Output ("jar: {0}" -f $jar)
Write-Output ("bytes: {0}" -f $item.Length)
Write-Output ("sha256: {0}" -f $sha)
