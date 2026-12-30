# Архитектура Kiroshi Shell (восстановлено по истории)

## Точка входа

История показывает `shell.qml` как корневой файл:

- `ShellRoot`
- `Variants` по `Quickshell.screens` для панели на каждом экране
- `Launcher {}`
- `Panels {}`
- В более раннем чтении `shell.qml` также прогревал синглтон `Wallpaper`, чтобы восстановление обоев происходило при запуске.

Фактическую текущую версию `shell.qml` нужно перечитать на диске.

## Модули, обнаруженные в истории

| Файл | Предполагаемая роль по истории |
|---|---|
| `shell.qml` | Точка входа, бары и общие окна |
| `Theme.qml` | Палитра, шрифты, геометрия и флаги отображения |
| `Ui.qml` | Состояние открытых панелей, фокусный монитор |
| `Bar.qml` | Верхняя/нижняя панель |
| `Launcher.qml` | Лаунчер, IPC и команды переключения панелей |
| `Panels.qml` | Общее окно для панелей |
| `Telemetry.qml` | Системная телеметрия |
| `Sys.qml` / `SysPanel.qml` / `SysContent.qml` | Системная информация и процессы |
| `CalendarContent.qml` | Календарь |
| `PowerContent.qml` | Меню питания |
| `Media.qml` | MPRIS через `playerctl` |
| `Volume.qml` | Громкость через `wpctl` |
| `Wallpaper.qml` / `WallpaperContent.qml` | Состояние и UI обоев |
| `Notif.qml` / `Toasts.qml` / `NotifyContent.qml` | Сервер уведомлений, всплывающие тосты, история |
| `Net.qml` / `WifiContent.qml` | Состояние сети и Wi-Fi-панель |
| `Bt.qml` / `BtContent.qml` | Bluetooth и панель устройств |
| `KbLayout.qml` | Индикатор/переключатель раскладки |
| `scripts/*` | Вспомогательные shell-скрипты |

Список отражает файлы, которые читались/создавались/редактировались в сессиях, но не является гарантией полного актуального дерева.

## Схема зависимостей (ориентировочно)

- `shell.qml` подключает `Bar`, `Launcher`, `Panels` и общие синглтоны.
- `Bar.qml` отображает индикаторы и открывает панели.
- `Launcher.qml` предоставляет IPC-методы для управления состоянием.
- `Ui.qml` хранит состояние открытых окон/панелей.
- `Panels.qml` выбирает компонент в зависимости от состояния `Ui`.
- `Theme.qml` задаёт единый внешний вид и флаги `show...`.
- `Telemetry.qml`, `Media.qml`, `Volume.qml`, `Wallpaper.qml`, `Notif.qml`, `Net.qml`, `Bt.qml`, `KbLayout.qml` предоставляют данные/операции соответствующим виджетам.

Не считать эту схему точной до просмотра исходников.

## IPC, упомянутый в истории

Ранее документировались вызовы:
- `qs -c kiroshi ipc call kiroshi toggleLauncher`
- `qs -c kiroshi ipc call kiroshi toggleSys`
- `qs -c kiroshi ipc call kiroshi toggleCalendar`
- `qs -c kiroshi ipc call kiroshi togglePower`
- `qs -c kiroshi ipc call kiroshi toggleWallpaper`
- `qs -c kiroshi ipc call kiroshi randomWallpaper`

В более поздней ветке появились методы для уведомлений, Wi-Fi, Bluetooth и раскладки. Перед использованием проверь, какие методы реально зарегистрированы.

## Интеграции

- Hyprland IPC (`hyprctl`) — рабочие столы, раскладка, оконное состояние.
- `hyprpaper` — обои.
- `playerctl` — медиаплееры.
- `wpctl` — громкость.
- `btop`, `ps`, `/proc/uptime` — системная панель.
- `hyprlock`, `grim`, `slurp`, `wl-copy`, `systemctl` — действия меню питания.
- Quickshell services — Notifications, SystemTray, Networking, Bluetooth: проверять доступность и точные API в установленной версии.
