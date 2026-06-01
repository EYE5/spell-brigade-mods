@echo off
chcp 65001>nul
title VANILLA - no mods
set "PS=%TEMP%\sb-install.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -Command "[Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12; try { Invoke-WebRequest 'https://github.com/EYE5/spell-brigade-mods/releases/download/latest/Install.ps1' -OutFile $env:TEMP\sb-install.ps1 -UseBasicParsing } catch { }"
if exist "%PS%" ( powershell -NoProfile -ExecutionPolicy Bypass -File "%PS%" -Action vanilla ) else ( echo No internet - use _ModManager\VANILLA.bat next to the game instead. )
echo.
pause
