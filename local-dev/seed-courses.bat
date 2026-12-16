@echo off
title BrainZone LMS - Seed Courses & Videos
cd /d "%~dp0"
where python >nul 2>&1
if %ERRORLEVEL% EQU 0 (
    python "%~dp0seed_courses.py" %*
) else (
    py -3 "%~dp0seed_courses.py" %*
)
if %ERRORLEVEL% NEQ 0 (
    echo.
    echo [ERROR] Seed khoa hoc that bai. Dam bao he thong da chay (start-services-ka.bat hoac start-services.bat).
)
pause
