@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0new-project.ps1" %*
pause
