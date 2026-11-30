@echo off
setlocal DisableDelayedExpansion
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\Menu.ps1" -PerformanceMonitor %*
set "result=%errorlevel%"
if "%~1"=="" pause
exit /b %result%
