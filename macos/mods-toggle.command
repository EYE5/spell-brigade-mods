#!/bin/bash
# The Spell Brigade — переключатель МОДЫ <-> ВАНИЛЬ в бутылке CrossOver (macOS). Работает БЕЗ интернета.
# Совместимо с системным bash 3.2. Запуск:  chmod +x mods-toggle.command && ./mods-toggle.command
set -uo pipefail

BOTTLES="$HOME/Library/Application Support/CrossOver/Bottles"
c_g() { printf '\033[32m%s\033[0m\n' "$1"; }
c_y() { printf '\033[33m%s\033[0m\n' "$1"; }
c_r() { printf '\033[31m%s\033[0m\n' "$1"; }

[ -d "$BOTTLES" ] || { c_r "Не найдены бутылки CrossOver."; exit 1; }
LIST=()
while IFS= read -r d; do [ -n "$d" ] && LIST+=("$d"); done < <(ls -1 "$BOTTLES" 2>/dev/null)
BOTTLE=""
if [ "${1:-}" != "" ] && [ -d "$BOTTLES/$1" ]; then BOTTLE="$BOTTLES/$1"
elif [ "${#LIST[@]}" -eq 1 ]; then BOTTLE="$BOTTLES/${LIST[0]}"
elif [ "${#LIST[@]}" -eq 0 ]; then c_r "Бутылок нет."; exit 1
else
  echo "Бутылки:"; i=1; for b in "${LIST[@]}"; do echo "  $i) $b"; i=$((i+1)); done
  printf "Номер: "; read -r n; sel="${LIST[$((n-1))]:-}"; [ -n "$sel" ] || { c_r "Неверный выбор."; exit 1; }
  BOTTLE="$BOTTLES/$sel"
fi
[ -d "$BOTTLE" ] || { c_r "Бутылка не найдена."; exit 1; }

GAME_EXE="$(find "$BOTTLE/drive_c" -iname 'TheSpellBrigade.exe' 2>/dev/null | head -n 1)"
[ -n "$GAME_EXE" ] || { c_r "Игра в бутылке не найдена."; exit 1; }
GAME_DIR="$(dirname "$GAME_EXE")"

if [ -f "$GAME_DIR/version.dll" ]; then
  mv -f "$GAME_DIR/version.dll" "$GAME_DIR/version.dll.off"; c_y "ВАНИЛЬ включена (без модов)."
elif [ -f "$GAME_DIR/version.dll.off" ]; then
  mv -f "$GAME_DIR/version.dll.off" "$GAME_DIR/version.dll"; c_g "МОДЫ включены."
else
  c_r "version.dll не найден — сначала запустите crossover-install.command."
fi
