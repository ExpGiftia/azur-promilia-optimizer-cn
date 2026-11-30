@echo off
setlocal DisableDelayedExpansion
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy RemoteSigned -File "%~dp0tools\Restore-Menu.ps1" %*
set "result=%errorlevel%"
if "%~1"=="" pause
exit /b %result%
