@echo off
rem Puts the WoW window back how it was.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0WideAzeroth.ps1" restore
echo.
pause

