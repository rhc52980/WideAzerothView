@echo off
rem Makes WideAzeroth span the game automatically every time you start it. Runs hidden when you log in to Windows.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0WideAzeroth.ps1" autostart %*
echo.
pause
