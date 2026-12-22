@echo off
set "AWAKEHASH_DIR=%~dp0"
cd /d "%TEMP%"
powershell -NoProfile -ExecutionPolicy Bypass -File "%AWAKEHASH_DIR%Uninstall.ps1" %*
