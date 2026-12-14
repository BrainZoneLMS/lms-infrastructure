@echo off
title LMS Services Stopper
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0stop-services.ps1"
pause
