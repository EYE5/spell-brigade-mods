#Requires -Version 5.1
<#
  The Spell Brigade — ОНЛАЙН-установщик модов (Windows).
  Скачивает актуальные моды с GitHub Releases и ставит их прямо в Steam-игру.
  Только ДОБАВЛЯЕТ файлы (version.dll, MelonLoader\, Mods\) — игру не трогает, всё обратимо.
  Тумблер моды/ваниль = включение/выключение version.dll.

  Распространяется как ОДИН Install.bat, который сам тянет этот скрипт из релиза.
  Параметры:  -Action menu|install|update|modded|vanilla|uninstall|status
              -GameDir <путь>   (если автоопределение не сработало)
              -RepoSlug owner/repo  (по умолчанию вшит при публикации)
#>
[CmdletBinding()]
param(
    [ValidateSet('menu','install','update','modded','vanilla','uninstall','status')]
    [string]$Action = 'menu',
    [string]$GameDir = '',
    [string]$RepoSlug = 'EYE5/spell-brigade-mods',
    [string]$Tag = 'latest'
)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$CacheDir = Join-Path $env:LOCALAPPDATA 'SpellBrigadeMods'

function Ok($m)   { Write-Host "  [OK]  $m" -ForegroundColor Green }
function Info($m) { Write-Host "       $m" -ForegroundColor Gray }
function Warn($m) { Write-Host "  [!]   $m" -ForegroundColor Yellow }
function Err($m)  { Write-Host "  [X]   $m" -ForegroundColor Red }
function Title($t){ Write-Host ""; Write-Host "  $t" -ForegroundColor Cyan }

function Test-GameRunning { [bool](Get-Process -Name 'TheSpellBrigade','EOSBootstrapper' -ErrorAction SilentlyContinue) }
function Assert-GameClosed {
    if (Test-GameRunning) { Err 'Игра запущена — закройте её полностью, DLL залочены.'; throw 'game-running' }
}

# --- найти папку игры: явный путь -> реестр Steam + libraryfolders.vdf -> типовые пути ---
function Find-GameDir {
    if ($GameDir -and (Test-Path (Join-Path $GameDir 'TheSpellBrigade.exe'))) { return $GameDir }
    $cands = New-Object System.Collections.Generic.List[string]
    $cands.Add('D:\SteamLibrary\steamapps\common\The Spell Brigade')
    $cands.Add('C:\Program Files (x86)\Steam\steamapps\common\The Spell Brigade')
    try {
        $sp = (Get-ItemProperty 'HKCU:\Software\Valve\Steam' -Name SteamPath -ErrorAction Stop).SteamPath
        if ($sp) {
            $cands.Add((Join-Path $sp 'steamapps\common\The Spell Brigade'))
            $vdf = Join-Path $sp 'steamapps\libraryfolders.vdf'
            if (Test-Path $vdf) {
                foreach ($ln in (Get-Content $vdf)) {
                    $mm = [regex]::Match($ln, '"path"\s+"(.+?)"')
                    if ($mm.Success) {
                        $p = $mm.Groups[1].Value -replace '\\\\','\'
                        $cands.Add((Join-Path $p 'steamapps\common\The Spell Brigade'))
                    }
                }
            }
        }
    } catch {}
    foreach ($c in $cands) { if (Test-Path (Join-Path $c 'TheSpellBrigade.exe')) { return $c } }
    return $null
}

function Get-State($g) {
    if (-not (Test-Path (Join-Path $g 'MelonLoader'))) { return 'NotInstalled' }
    if (Test-Path (Join-Path $g 'version.dll'))     { return 'Modded' }
    if (Test-Path (Join-Path $g 'version.dll.off')) { return 'Vanilla' }
    return 'NotInstalled'
}

function Show-Status {
    Title 'Статус'
    Info "Репозиторий: $RepoSlug (релиз: $Tag)"
    $g = Find-GameDir
    if (-not $g) { Warn 'Игра не найдена автоматически. Укажите -GameDir <путь к папке игры>.'; return $g }
    Info "Игра: $g"
    switch (Get-State $g) {
        'NotInstalled' { Warn 'Моды НЕ установлены (чистая ваниль).' }
        'Modded'       { Ok   'Режим: МОДЫ ВКЛЮЧЕНЫ.' }
        'Vanilla'      { Ok   'Режим: ВАНИЛЬ (загрузчик отключён).' }
    }
    if (Test-GameRunning) { Warn 'Сейчас игра ЗАПУЩЕНА — изменения недоступны.' }
    return $g
}

function Dl($name, $out) {
    $url = "https://github.com/$RepoSlug/releases/download/$Tag/$name"
    try { Invoke-WebRequest -Uri $url -OutFile $out -UseBasicParsing }
    catch { Err "Не удалось скачать $name`n       $url`n       $($_.Exception.Message)"; throw 'download' }
}

# Скачивает base (с кэшем по sha) и mods. Возвращает пути к zip'ам.
function Ensure-Payload {
    New-Item -ItemType Directory -Force -Path $CacheDir | Out-Null
    $manifest = Join-Path $env:TEMP 'sb-manifest.json'
    Info 'Проверяю актуальную версию...'
    Dl 'manifest.json' $manifest
    $m = Get-Content $manifest -Raw | ConvertFrom-Json
    Info "Версия релиза: $($m.release)"

    $baseZip = Join-Path $CacheDir 'melonloader-base.zip'
    $have = (Test-Path $baseZip) -and ((Get-FileHash $baseZip -Algorithm SHA256).Hash -ieq $m.baseSha256)
    if ($have) { Info 'База MelonLoader из кэша (актуальна) — не качаю.' }
    else { Info 'Качаю базу MelonLoader (~60 МБ, один раз на версию)...'; Dl 'melonloader-base.zip' $baseZip }

    $modsZip = Join-Path $env:TEMP 'sb-mods.zip'
    Info 'Качаю моды...'
    Dl 'mods.zip' $modsZip
    return @{ Base = $baseZip; Mods = $modsZip }
}

function Expand-To($zip, $dest) {
    # destination must NOT pre-exist: .NET Framework's ExtractToDirectory throws if it does.
    if (Test-Path $dest) { Remove-Item $dest -Recurse -Force }
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [System.IO.Compression.ZipFile]::ExtractToDirectory($zip, $dest)
}

function Do-Install {
    $g = Find-GameDir
    if (-not $g) { Err 'Игра не найдена. Запустите с -GameDir "путь к папке The Spell Brigade".'; return }
    Assert-GameClosed
    Title 'Установка / обновление модов с GitHub'
    Info "Игра: $g"
    $p = Ensure-Payload

    $tmpBase = Join-Path $env:TEMP 'sb-base'
    Expand-To $p.Base $tmpBase
    # base = version.dll + MelonLoader\ + пустые Plugins/UserLibs. Аддитивно через robocopy.
    Copy-Item (Join-Path $tmpBase 'version.dll') (Join-Path $g 'version.dll') -Force
    $off = Join-Path $g 'version.dll.off'; if (Test-Path $off) { Remove-Item $off -Force }
    & robocopy (Join-Path $tmpBase 'MelonLoader') (Join-Path $g 'MelonLoader') /E /NFL /NDL /NJH /NJS /NP /R:1 /W:1 | Out-Null
    foreach ($d in @('Plugins','UserLibs')) { New-Item -ItemType Directory -Force -Path (Join-Path $g $d) | Out-Null }
    Ok 'База MelonLoader установлена.'

    $tmpMods = Join-Path $env:TEMP 'sb-mods'
    Expand-To $p.Mods $tmpMods
    $modsDst = Join-Path $g 'Mods'; New-Item -ItemType Directory -Force -Path $modsDst | Out-Null
    Get-ChildItem $tmpMods -Filter *.dll | ForEach-Object { Copy-Item $_.FullName $modsDst -Force; Ok "мод: $($_.Name)" }

    Write-LocalTools $g
    Ok 'Готово. Режим: МОДЫ ВКЛЮЧЕНЫ. Запускайте игру через Steam (F1 — окно конфигов).'
    Info "Офлайн-откат на ваниль: $g\_ModManager\VANILLA.bat"
}

# Кладёт офлайн-тумблеры рядом с игрой (работают без интернета — только переименование version.dll)
function Write-LocalTools($g) {
    $dir = Join-Path $g '_ModManager'
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    $vanilla = @'
@echo off
chcp 65001>nul
title VANILLA - no mods
for %%I in ("%~dp0..") do set "GAME=%%~fI"
if exist "%GAME%\version.dll" ( ren "%GAME%\version.dll" version.dll.off & echo VANILLA: zagruzchik vyklyuchen - igra bez modov. ) else if exist "%GAME%\version.dll.off" ( echo Uzhe vanil. ) else ( echo Mody ne ustanovleny. )
echo.
pause
'@
    $modson = @'
@echo off
chcp 65001>nul
title MODS ON
for %%I in ("%~dp0..") do set "GAME=%%~fI"
if exist "%GAME%\version.dll.off" ( ren "%GAME%\version.dll.off" version.dll & echo MODY VKLYUCHENY. ) else if exist "%GAME%\version.dll" ( echo Uzhe vklyucheny. ) else ( echo Mody ne ustanovleny - zapustite Install.bat. )
echo.
pause
'@
    [System.IO.File]::WriteAllText((Join-Path $dir 'VANILLA.bat'), $vanilla, (New-Object System.Text.UTF8Encoding($false)))
    [System.IO.File]::WriteAllText((Join-Path $dir 'MODS-ON.bat'), $modson, (New-Object System.Text.UTF8Encoding($false)))
}

function Set-Modded {
    $g = Find-GameDir; if (-not $g) { Err 'Игра не найдена.'; return }
    Assert-GameClosed
    if ((Get-State $g) -eq 'NotInstalled') { Warn 'Моды не установлены — ставлю.'; Do-Install; return }
    $on = Join-Path $g 'version.dll'; $off = Join-Path $g 'version.dll.off'
    if (Test-Path $on) { Ok 'Уже включено.'; return }
    if (Test-Path $off) { Rename-Item $off 'version.dll' -Force; Ok 'МОДЫ ВКЛЮЧЕНЫ.' } else { Warn 'version.dll нет — переустановите.' }
}

function Set-Vanilla {
    $g = Find-GameDir; if (-not $g) { Err 'Игра не найдена.'; return }
    Assert-GameClosed
    $on = Join-Path $g 'version.dll'; $off = Join-Path $g 'version.dll.off'
    if (Test-Path $on) {
        if (Test-Path $off) { Remove-Item $off -Force }
        Rename-Item $on 'version.dll.off' -Force
        Ok 'ВАНИЛЬ ВКЛЮЧЕНА — игра без модов. Файлы модов на месте.'
    } elseif (Test-Path $off) { Ok 'Уже ваниль.' } else { Ok 'Моды не установлены — игра и так чистая.' }
}

function Uninstall-All {
    $g = Find-GameDir; if (-not $g) { Err 'Игра не найдена.'; return }
    Assert-GameClosed
    Title 'Удаление модов'
    foreach ($t in @('version.dll','version.dll.off','MelonLoader','Mods','Plugins','UserLibs','_ModManager')) {
        $p = Join-Path $g $t; if (Test-Path $p) { Remove-Item $p -Recurse -Force; Ok "удалено: $t" }
    }
    Warn 'UserData (ваши настройки) оставлены. Удалить вручную при желании.'
    Ok 'Игра возвращена в ваниль.'
}

function Show-Menu {
    while ($true) {
        Clear-Host
        Write-Host ""
        Write-Host "  ============================================" -ForegroundColor White
        Write-Host "   The Spell Brigade — установщик модов (online)" -ForegroundColor White
        Write-Host "  ============================================" -ForegroundColor White
        Show-Status | Out-Null
        Write-Host ""
        Write-Host "   1  Установить / обновить (скачать с GitHub)" -ForegroundColor White
        Write-Host "   2  ВКЛЮЧИТЬ моды" -ForegroundColor Green
        Write-Host "   3  ВЫКЛЮЧИТЬ моды (ваниль)  <- быстрый откат" -ForegroundColor Yellow
        Write-Host "   4  Удалить моды" -ForegroundColor White
        Write-Host "   0  Выход" -ForegroundColor DarkGray
        Write-Host ""
        $c = Read-Host "   Выбор"
        try {
            switch ($c) {
                '1' { Do-Install }
                '2' { Set-Modded }
                '3' { Set-Vanilla }
                '4' { if ((Read-Host '   Точно удалить? (y/n)') -eq 'y') { Uninstall-All } }
                '0' { return }
                default { Warn 'Нет такого пункта.' }
            }
        } catch { if ("$_" -notin 'game-running','download') { Err $_ } }
        Write-Host ""; Read-Host "   Enter — продолжить" | Out-Null
    }
}

switch ($Action) {
    'menu'      { Show-Menu }
    'install'   { Do-Install }
    'update'    { Do-Install }
    'modded'    { Set-Modded }
    'vanilla'   { Set-Vanilla }
    'uninstall' { Uninstall-All }
    'status'    { Show-Status | Out-Null }
}
