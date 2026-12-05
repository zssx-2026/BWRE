@echo off
rem BWRE/1 awk launcher. Finds gawk/awk (PATH, then the awk that ships with Git
rem for Windows) and runs the engine with the canonical module order.
setlocal
set "AWK="
call :find gawk.exe
if not defined AWK call :find awk.exe
if not defined AWK call :findgit
if not defined AWK goto :noawk
rem gawk counts UTF-8 code points (tab widths are measured in code points) only
rem in a UTF-8 locale; C would count bytes.
set "LC_ALL=C.UTF-8"
"%AWK%" -f "%~dp0src\bwre_core.awk" -f "%~dp0src\bwre_scene.awk" -f "%~dp0src\bwre_layout.awk" -f "%~dp0src\bwre_hit.awk" -f "%~dp0src\bwre_engine.awk" -f "%~dp0src\bwre_cli.awk" %*
exit /b %ERRORLEVEL%

:find
for %%P in (%1) do if not defined AWK set "AWK=%%~$PATH:P"
exit /b 0

:findgit
for /f "delims=" %%G in ('where git 2^>nul') do if not defined AWK call :try "%%~dpG..\usr\bin\gawk.exe"
for /f "delims=" %%G in ('where git 2^>nul') do if not defined AWK call :try "%%~dpG..\usr\bin\awk.exe"
exit /b 0

:try
if exist %1 set "AWK=%~1"
exit /b 0

:noawk
echo bwre-awk: no awk interpreter found (install gawk, or run code/awk/bwre.sh under WSL) 1>&2
exit /b 127
