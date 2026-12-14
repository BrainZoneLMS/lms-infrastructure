@echo off
title BrainZone LMS - Start Full Stack
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0start-services.ps1"
if %ERRORLEVEL% NEQ 0 (
    echo.
    echo [ERROR] Failed to run start-services.ps1. Run check-env.bat to diagnose.
)
pause
