#!/bin/bash
# The Spell Brigade — ОНЛАЙН-установка модов в бутылку CrossOver (macOS, Apple Silicon).
# Скачивает актуальные моды с GitHub Releases и ставит в папку игры внутри бутылки.
# Совместимо с системным bash 3.2. Запуск:  chmod +x crossover-install.command && ./crossover-install.command
set -uo pipefail

REPO="EYE5/spell-brigade-mods"
TAG="latest"
BASEURL="https://github.com/$REPO/releases/download/$TAG"
CACHE="$HOME/Library/Caches/SpellBrigadeMods"
BOTTLES="$HOME/Library/Application Support/CrossOver/Bottles"

c_g() { printf '\033[32m%s\033[0m\n' "$1"; }
c_y() { printf '\033[33m%s\033[0m\n' "$1"; }
c_r() { printf '\033[31m%s\033[0m\n' "$1"; }
hr()  { printf '%s\n' "------------------------------------------------------------"; }

echo; hr; echo "  The Spell Brigade — онлайн-установка модов (CrossOver)"; hr
echo "  Репозиторий: $REPO"

command -v curl  >/dev/null 2>&1 || { c_r "Нет curl."; exit 1; }
command -v unzip >/dev/null 2>&1 || { c_r "Нет unzip."; exit 1; }
[ -d "$BOTTLES" ] || { c_r "Не найдены бутылки CrossOver: $BOTTLES"; exit 1; }
mkdir -p "$CACHE"

# --- выбрать бутылку (bash 3.2: без mapfile) ---
LIST=()
while IFS= read -r d; do [ -n "$d" ] && LIST+=("$d"); done < <(ls -1 "$BOTTLES" 2>/dev/null)
BOTTLE=""
if [ "${1:-}" != "" ] && [ -d "$BOTTLES/$1" ]; then BOTTLE="$BOTTLES/$1"
elif [ "${#LIST[@]}" -eq 0 ]; then c_r "Бутылок нет."; exit 1
elif [ "${#LIST[@]}" -eq 1 ]; then BOTTLE="$BOTTLES/${LIST[0]}"
else
  echo "Бутылки:"; i=1; for b in "${LIST[@]}"; do echo "  $i) $b"; i=$((i+1)); done
  printf "Номер бутылки с игрой: "; read -r n; sel="${LIST[$((n-1))]:-}"
  [ -n "$sel" ] || { c_r "Неверный выбор."; exit 1; }; BOTTLE="$BOTTLES/$sel"
fi
echo "Бутылка: $BOTTLE"

# --- найти папку игры (BSD find: без -quit) ---
GAME_EXE="$(find "$BOTTLE/drive_c" -iname 'TheSpellBrigade.exe' 2>/dev/null | head -n 1)"
[ -n "$GAME_EXE" ] || { c_r "В бутылке не найден TheSpellBrigade.exe (установлена ли игра?)."; exit 1; }
GAME_DIR="$(dirname "$GAME_EXE")"
c_g "Игра найдена: $GAME_DIR"
if pgrep -if "TheSpellBrigade" >/dev/null 2>&1; then c_y "Игра запущена — закройте и повторите."; exit 1; fi

# --- скачать manifest, base (кэш по sha), mods ---
TMP="$(mktemp -d)"; trap 'rm -rf "$TMP"' EXIT
echo "Проверяю актуальную версию..."
curl -fsSL "$BASEURL/manifest.json" -o "$TMP/manifest.json" || { c_r "Не скачать manifest.json (есть ли релиз '$TAG'?)."; exit 1; }
BASESHA="$(grep -o '"baseSha256"[^,}]*' "$TMP/manifest.json" | sed 's/.*"baseSha256"[[:space:]]*:[[:space:]]*"//; s/".*//')"
REL="$(grep -o '"release"[^,}]*' "$TMP/manifest.json" | sed 's/.*"release"[[:space:]]*:[[:space:]]*"//; s/".*//')"
echo "Версия релиза: $REL"

BASEZIP="$CACHE/melonloader-base.zip"
need_base=1
if [ -f "$BASEZIP" ]; then
  cur="$(shasum -a 256 "$BASEZIP" | awk '{print $1}')"
  [ "$cur" = "$BASESHA" ] && need_base=0
fi
if [ "$need_base" -eq 1 ]; then echo "Качаю базу MelonLoader (~60 МБ, один раз на версию)..."; curl -fL "$BASEURL/melonloader-base.zip" -o "$BASEZIP" || { c_r "Не скачать базу."; exit 1; }
else echo "База MelonLoader из кэша (актуальна)."; fi
echo "Качаю моды..."
curl -fL "$BASEURL/mods.zip" -o "$TMP/mods.zip" || { c_r "Не скачать mods.zip."; exit 1; }

# --- установка (аддитивно) ---
echo "Устанавливаю..."
unzip -oq "$BASEZIP" -d "$TMP/base"
cp -f "$TMP/base/version.dll" "$GAME_DIR/version.dll"
[ -f "$GAME_DIR/version.dll.off" ] && rm -f "$GAME_DIR/version.dll.off"
mkdir -p "$GAME_DIR/MelonLoader"; cp -R "$TMP/base/MelonLoader/." "$GAME_DIR/MelonLoader/"
mkdir -p "$GAME_DIR/Plugins" "$GAME_DIR/UserLibs"
unzip -oq "$TMP/mods.zip" -d "$TMP/mods"
mkdir -p "$GAME_DIR/Mods"; cp -f "$TMP/mods/"*.dll "$GAME_DIR/Mods/"
c_g "Файлы установлены."

# --- DLL-override version=native,builtin ---
set_override_via_wine() {
  local wine
  for wine in \
    "/Applications/CrossOver.app/Contents/SharedSupport/CrossOver/bin/wine" \
    "/Applications/CrossOver.app/Contents/SharedSupport/CrossOver/bin/wine64" \
    "/Applications/CrossOver.app/Contents/SharedSupport/CrossOver/bin/wineloader"
  do
    if [ -x "$wine" ]; then
      WINEPREFIX="$BOTTLE" WINEDEBUG=-all "$wine" reg add 'HKCU\Software\Wine\DllOverrides' /v version /d native,builtin /f >/dev/null 2>&1 && return 0
    fi
  done
  return 1
}
set_override_via_userreg() {
  local reg="$BOTTLE/user.reg"; [ -f "$reg" ] || return 1
  grep -q '"version"="native,builtin"' "$reg" && return 0
  grep -q 'DllOverrides' "$reg" && return 1
  printf '\n[Software\\\\Wine\\\\DllOverrides] 1700000000\n"version"="native,builtin"\n' >> "$reg"; return 0
}
echo "Включаю DLL-override (version = native,builtin)..."
if set_override_via_wine; then c_g "Override включён (wine)."
elif set_override_via_userreg; then c_g "Override записан в user.reg."
else c_y "Override не выставлен автоматически — сделайте вручную (winecfg -> Libraries -> version: native,builtin)."; fi

hr
c_g "ГОТОВО. Запускайте игру в бутылке. F1 — окно конфигов модов."
echo "Откат на ваниль: mods-toggle.command  (или переименуйте version.dll -> version.dll.off в $GAME_DIR)"
echo "Лог: $GAME_DIR/MelonLoader/Latest.log"
hr
