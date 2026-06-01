# The Spell Brigade — моды

MelonLoader-моды для The Spell Brigade: **ModConfigManager** (окно настроек, F1), **LiveStats**
(счётчик урона/DPS/киллов по заклинаниям) и **Minimap** (миникарта). Моды чисто клиентские,
безопасны для кооператива. Установка только **добавляет** файлы в игру и полностью обратима;
переключение «моды ⇄ ваниль» — в один клик.

## Windows

1. Скачайте **[Install.bat](https://github.com/EYE5/spell-brigade-mods/releases/download/latest/Install.bat)**
   (Releases → latest → `Install.bat`).
2. Закройте игру. Запустите `Install.bat` → пункт **1 (Установить/обновить)**.
   Скрипт сам найдёт игру в Steam и скачает всё актуальное с GitHub.
3. Запускайте игру как обычно через Steam. В игре **F1** — окно конфигов, **F8** — диагностика.

**Если моды что-то сломали** — рядом с игрой появляется папка `_ModManager` с `VANILLA.bat`
(работает офлайн): запустите его, и игра пойдёт без модов. Обратно — `MODS-ON.bat`.
В Steam можно «Проверить целостность файлов» — она не трогает добавленные файлы.

## macOS (CrossOver, Apple Silicon)

1. Скачайте **[crossover-install.command](https://github.com/EYE5/spell-brigade-mods/releases/download/latest/crossover-install.command)**
   и **[mods-toggle.command](https://github.com/EYE5/spell-brigade-mods/releases/download/latest/mods-toggle.command)**.
2. В Терминале:
   ```bash
   chmod +x ~/Downloads/crossover-install.command ~/Downloads/mods-toggle.command
   xattr -dr com.apple.quarantine ~/Downloads/*.command
   ~/Downloads/crossover-install.command
   ```
   Скрипт найдёт бутылку и игру, скачает моды, включит DLL-override `version=native,builtin`.
3. Нужен **CrossOver 24/25** и уже установленная в бутылке игра. Откат на ваниль — `mods-toggle.command`.

Подробности и диагностика — в установщике и в логе `…/MelonLoader/Latest.log` внутри бутылки.

## Как это устроено

Релизы содержат: `melonloader-base.zip` (рантайм MelonLoader, ~60 МБ, редко меняется, кэшируется),
`mods.zip` (сами моды, обновляются часто), `manifest.json` (версии и SHA-256). Установщик качает
большой base только когда он изменился. Загрузчик висит на `version.dll`; «ваниль» = его отключение.

> После обновления игры в Steam моды могут временно не подходить (сменился `GameAssembly.dll`) —
> переключитесь на ваниль, пока не выйдет новый релиз.
