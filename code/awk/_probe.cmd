@echo off
setlocal
set AWK=D:\program\Git\usr\bin\gawk.exe
echo --default--
%AWK% -f "%~dp0_probe.awk"
echo --C.UTF-8--
set LC_ALL=C.UTF-8
%AWK% -f "%~dp0_probe.awk"
echo --C--
set LC_ALL=C
%AWK% -f "%~dp0_probe.awk"
exit /b 0
