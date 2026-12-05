@echo off
rem Leave this open: it spans WoW Forever across your monitors every time the game starts. See README.md.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0WideAzeroth.ps1" watch %*
pause
