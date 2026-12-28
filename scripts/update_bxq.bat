@echo off
setlocal
cd /d "%~dp0.."

echo ============================================
echo   BXQ Auto-Updater ^& MT5 Builder
echo ============================================
echo.

echo [1/2] Pulling latest code from GitHub...
git pull --ff-only origin main
if errorlevel 1 (
    echo.
    echo [ERROR] git pull failed. Please check your internet connection or git status.
    pause
    exit /b 1
)

echo.
echo [2/2] Compiling and deploying latest BXQ EA to MT5...
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0build.ps1"
if errorlevel 1 (
    echo.
    echo [ERROR] Build failed. See messages above.
    pause
    exit /b 1
)

echo.
echo ============================================
echo   DONE! Refresh Expert Advisors in MT5.
echo ============================================
pause
