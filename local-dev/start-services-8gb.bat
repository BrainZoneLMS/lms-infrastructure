@echo off
title BrainZone LMS - Start 8GB Mode (Thanh)
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0start-services.ps1" -Profile thanh -LowRam
if %ERRORLEVEL% NEQ 0 (
    echo.
    echo [ERROR] Khong the khoi dong che do 8GB. Hay chay check-env.bat de xem nguyen nhan.
)
pause
