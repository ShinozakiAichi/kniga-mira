@echo off
chcp 65001 >nul
cd /d "%~dp0"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0Setup-Editor.ps1"
echo.
set /p "bookClose=Нажмите Enter, чтобы закрыть: "
