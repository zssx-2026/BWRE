# build.ps1 - build Bwre.dll (library) and BwreCli.exe with the .NET Framework 4.0 C# compiler.
$ErrorActionPreference = "Stop"
$csc = Join-Path $env:WINDIR "Microsoft.NET\Framework64\v4.0.30319\csc.exe"
if (-not (Test-Path $csc)) { $csc = Join-Path $env:WINDIR "Microsoft.NET\Framework\v4.0.30319\csc.exe" }
if (-not (Test-Path $csc)) { throw "csc.exe not found" }
$root = Split-Path -Parent $MyInvocation.MyCommand.Path
$bin = Join-Path $root "bin"
New-Item -ItemType Directory -Force -Path $bin | Out-Null

& $csc /nologo /target:library /optimize+ /out:"$bin\Bwre.dll" "$root\src\Bwre.cs"
if ($LASTEXITCODE -ne 0) { throw "library build failed" }

& $csc /nologo /target:exe /optimize+ /out:"$bin\BwreCli.exe" /r:"$bin\Bwre.dll" "$root\src\Cli.cs"
if ($LASTEXITCODE -ne 0) { throw "cli build failed" }

if (Test-Path "$root\demo\WinFormsDemo.cs") {
    & $csc /nologo /target:winexe /optimize+ /out:"$bin\BwreDemo.exe" /r:"$bin\Bwre.dll" /r:System.Windows.Forms.dll /r:System.Drawing.dll "$root\demo\WinFormsDemo.cs"
    if ($LASTEXITCODE -ne 0) { throw "demo build failed" }
}

Write-Host "built $bin\Bwre.dll"
Write-Host "built $bin\BwreCli.exe"
