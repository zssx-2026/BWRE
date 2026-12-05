# build.ps1 - build Bwre.dll (library) and BwreCli.exe with the .NET Framework 4.0 VB compiler.
$ErrorActionPreference = "Stop"
$vbc = Join-Path $env:WINDIR "Microsoft.NET\Framework64\v4.0.30319\vbc.exe"
if (-not (Test-Path $vbc)) { $vbc = Join-Path $env:WINDIR "Microsoft.NET\Framework\v4.0.30319\vbc.exe" }
if (-not (Test-Path $vbc)) { throw "vbc.exe not found" }
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$bin = Join-Path $root "bin"
New-Item -ItemType Directory -Force -Path $bin | Out-Null

& $vbc /nologo /target:library /optimize+ /out:"$bin\Bwre.dll" "$root\src\Bwre.vb"
if ($LASTEXITCODE -ne 0) { throw "library build failed" }

& $vbc /nologo /target:exe /optimize+ /out:"$bin\BwreCli.exe" /r:"$bin\Bwre.dll" /r:System.dll "$root\src\Cli.vb"
if ($LASTEXITCODE -ne 0) { throw "cli build failed" }

if (Test-Path "$root\demo\WinFormsDemo.vb") {
    & $vbc /nologo /target:winexe /optimize+ /out:"$bin\BwreDemo.exe" /r:"$bin\Bwre.dll" /r:System.Windows.Forms.dll /r:System.Drawing.dll "$root\demo\WinFormsDemo.vb"
    if ($LASTEXITCODE -ne 0) { throw "demo build failed" }
}

Write-Host "built $bin\Bwre.dll"
Write-Host "built $bin\BwreCli.exe"
