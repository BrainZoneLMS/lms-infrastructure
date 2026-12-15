@echo off
title BrainZone LMS - Start Ka Mode (Course & Community)
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0start-services.ps1" -Profile ka %*
if %ERRORLEVEL% NEQ 0 (
    echo.
    echo [ERROR] Khong the khoi dong che do Ka. Hay chay check-env.bat de xem nguyen nhan.
)
pause
