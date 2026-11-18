@echo off
rem Installs the addon into your WoW Forever AddOns folder.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Install.ps1" %*
echo.
pause

