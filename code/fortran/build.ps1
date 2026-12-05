# Build the BWRE/1 Fortran CLI on Windows (MinGW gfortran).
# A large stack reserve is requested because the engine keeps its rect tables
# and canonical output buffer on the stack.
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$args = @(
  '-std=f2008', '-O2', '-Wall', '-Wextra', '-Wno-unused-dummy-argument',
  '-Wl,--stack,33554432',
  '-o', 'bwre.exe', 'bwre_engine.f90', 'bwre_cli.f90'
)
& gfortran $args
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
Remove-Item -ErrorAction SilentlyContinue bwre_engine.mod
Write-Output 'built code/fortran/bwre.exe'
