@echo off
chcp 65001>nul
title The Spell Brigade - Mod Installer
set "PS=%TEMP%\sb-install.ps1"
echo Downloading installer from GitHub...
powershell -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12; try { Invoke-WebRequest 'https://github.com/EYE5/spell-brigade-mods/releases/download/latest/Install.ps1' -OutFile $env:TEMP\sb-install.ps1 -UseBasicParsing } catch { Write-Host $_.Exception.Message -ForegroundColor Red; pause; exit 1 }"
if not exist "%PS%" ( echo Download failed. & pause & exit /b 1 )
powershell -NoProfile -ExecutionPolicy Bypass -File "%PS%" -Action menu
