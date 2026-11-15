@echo off
setlocal
set LC_ALL=C.UTF-8
D:\program\Git\usr\bin\gawk.exe "BEGIN{printf \"a\\nb\\n\"}" > "%~dp0_o.bin"
exit /b 0
