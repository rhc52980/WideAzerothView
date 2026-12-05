@echo off
rem Removes the automatic start.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0WideAzeroth.ps1" noautostart %*
echo.
pause
