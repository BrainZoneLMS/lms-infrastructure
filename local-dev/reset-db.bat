@echo off
title BrainZone LMS - Reset Database
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0reset-db.ps1" %*
pause
