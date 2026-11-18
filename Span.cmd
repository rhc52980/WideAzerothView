@echo off
rem Stretches the WoW Forever window across all monitors. See README.md.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0WideAzeroth.ps1" span %*
echo.
pause

