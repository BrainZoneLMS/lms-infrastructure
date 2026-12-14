@echo off
title BrainZone LMS - Environment Preflight Check
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0start-services.ps1" -CheckOnly
echo.
pause
