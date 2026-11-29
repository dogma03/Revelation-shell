# kiroshi — Quickshell-оболочка в стиле Cyberpunk 2077

Чистый терминальный десктоп: палитра из [kiroshi-shell](https://github.com/cdmorozov/kiroshi-shell)
(`#081020` фон, `#4fa3ae` акцент), всё моноширинным JetBrainsMono, без скруглений и без «неона».
Конфиг самодостаточный: `~/.config/quickshell/kiroshi`, ничего в системе не патчит.

## Установка

```bash
sudo pacman -S quickshell        # пакет есть в extra
```

Больше ничего не нужно: все данные берутся из уже установленных у тебя программ —
`wpctl` (pipewire), `playerctl`, `ps`, `/proc`, `kitty` + `btop`, `grim`/`slurp`,
`hyprpaper` (обои), `hyprlock`, `systemctl`, `nmcli` не требуется.

## Включить / выключить

```bash
kiroshi-mode on        # остановить noctalia, запустить kiroshi
kiroshi-mode off       # вернуть noctalia
kiroshi-mode toggle
kiroshi-mode status
```

Хоткеи **не менялись**. `hyprland.lua` по-прежнему вызывает `noctalia`, но в режиме
kiroshi это перехватывает прослойка `~/.local/bin/noctalia`, поэтому:

- `Super + R` → `noctalia msg panel-toggle launcher` → мой лаунчер;
- автозапуск `hl.exec_cmd("noctalia")` → запускает kiroshi (если режим включён);
- `noctalia msg session lock` → `hyprlock`.

Состояние лежит в `~/.local/state/kiroshi/mode`, логи — в
`~/.local/state/kiroshi/logs/`. При `off` заодно останавливается `hyprpaper`
(у noctalia своя подложка), при `on` обои поднимаются заново.
Если quickshell не установлен, `kiroshi-mode on`
скажет об этом и ничего не сломает; прослойка тоже откатится на настоящую noctalia.

Хочешь включать автоматически при входе — добавь user-юнит:

```ini
# ~/.config/systemd/user/kiroshi.service
[Unit]
Description=kiroshi shell
After=graphical-session.target
[Service]
Type=oneshot
ExecStart=%h/.local/bin/kiroshi-mode on
[Install]
WantedBy=graphical-session.target
```

## Что есть

**Бар** (по одному на каждый монитор, `Variants` по `Quickshell.screens`):
логотип, воркспейсы, заголовок активного окна, сейчас играет, громкость,
cpu / mem / bat, часы с кандзи-днём недели, питание, мигающий курсор.

**Лаунчер** — нумерованный список приложений с поиском, иконками и описаниями.
Строка, начинающаяся с `>`, выполняется как шелл-команда
(`> sudo pacman -Syu`). Enter — запустить, Esc — закрыть.

**Панель системы** (клик по `cpu`/`mem`) — топ-8 процессов по CPU, кнопки `btop`
и `kill heaviest`, uptime.

**Календарь** (клик по часам) — месяц, дни недели кандзи 日月火水木金土,
сегодняшний день залит акцентом, листается `‹ ›`.

**Питание** (`⏻` справа) — lock (hyprlock), screenshot (grim + slurp в буфер),
logout, suspend, reboot, shutdown.

**Обои** (`▦` справа, рядом с `⏻`) — сетка миниатюр из `~/Wallpapers`
(jpg/jpeg/png/webp, до двух уровней вложенности). Клик по картинке сразу
ставит её на все мониторы через `hyprpaper`, текущая обведена акцентом.
Внизу: `random`, `refresh`, `open folder`. Выбор запоминается в
`~/.local/state/kiroshi/wallpaper` и восстанавливается при следующем запуске.

**Медиа** (появляется, когда что-то играет) — `❚❚ исполнитель — трек`;
клик — play/pause, колесо — prev/next.

**Громкость** — `vol 42%`; клик — mute, колесо — ±5% (`wpctl`).

## Управление

| Где | Действие |
| --- | --- |
| клик по `KIROSHI` | лаунчер |
| `Super + R` (существующий хоткей) | лаунчер |
| клик по `cpu` / `mem` | панель процессов |
| клик по часам | календарь |
| клик по `⏻` | питание |
| клик по `▦` | выбор обоев |
| клик по миниатюре | поставить обои на все мониторы |
| `random` / `refresh` / `open folder` | случайные / перечитать папку / открыть `~/Wallpapers` |
| Esc / клик мимо | закрыть попап |
| колесо на громкости | ±5% |
| клик на громкости | mute |
| колесо на треке | prev / next |

IPC (полезно для собственных биндов, если захочешь):

```bash
qs -c kiroshi ipc call kiroshi toggleLauncher
qs -c kiroshi ipc call kiroshi toggleSys
qs -c kiroshi ipc call kiroshi toggleCalendar
qs -c kiroshi ipc call kiroshi togglePower
qs -c kiroshi ipc call kiroshi toggleWallpaper
qs -c kiroshi ipc call kiroshi randomWallpaper
```

## Кастомизация

Все настройки — в **`Theme.qml`**:

- палитра (`bg`, `surface`, `line`, `fg`, `muted`, `dim`, `accent`, `warn`, `alert`);
- шрифты (`mono`, `ui`, `text`) — поставь Rajdhani/Tektur и переключи;
- геометрия (`barHeight`, `pad`, `gap`, `radius`);
- поведение (`barPosition` — `"top"`/`"bottom"`, `brand`, `kanjiWeekday`,
  `blinkCursor`, `showCpu/Mem/Bat/Volume/Media/Wallpaper/Power`, `telemetryInterval`);
- лаунчер (`launcherWidth`, `launcherRows`, `launcherRowHeight`).

## Файлы

```
shell.qml            точка входа: бар на каждый монитор + лаунчер + попапы
Theme.qml            все настройки и палитра
Ui.qml               состояние окон (что открыто), фокусный монитор
Bar.qml              панель
Launcher.qml         лаунчер + IPC
Panels.qml           общее окно для попапов
SysContent.qml       топ процессов
WallpaperContent.qml сетка обоев
CalendarContent.qml  календарь
PowerContent.qml     питание
Media.qml            MPRIS через playerctl (scripts/media.sh)
Volume.qml           громкость через wpctl (scripts/volume.sh)
Telemetry.qml        cpu/mem/bat/uptime (scripts/telemetry.sh)
Wallpaper.qml        список обоев и установка через hyprpaper
Sys.qml              синглтоны источников (один опрос на все мониторы)
Runner.qml           одноразовый запуск команды
scripts/*.sh         опрос и управление
```

## Если что-то не так

- Бар пропал: `kiroshi-mode status`, лог `~/.local/state/kiroshi/logs/kiroshi.log`.
- Перезапустить: `kiroshi-mode off && kiroshi-mode on`, либо `pkill -f "quickshell -c kiroshi"`.
- В режиме kiroshi `qs -c noctalia-shell ...` (например, из старых скриптов) не работает —
  это ожидаемо: такой конфиг больше не запущен.
