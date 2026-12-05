@echo off
rem Starts WoW Forever (if it can find it), puts it in Windowed mode, and spans it across your monitors.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0WideAzeroth.ps1" play %*
echo.
pause
