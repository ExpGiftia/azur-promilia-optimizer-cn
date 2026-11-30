@echo off
setlocal DisableDelayedExpansion
rem Use process-scoped Bypass so downloaded ZIP scripts can run.
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -ExecutionPolicy Bypass -File "%~dp0tools\%~n0.ps1" %*
exit /b %errorlevel%
