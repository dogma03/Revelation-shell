#!/usr/bin/env bash
# Поставить обои на все мониторы через hyprpaper и запомнить выбор.
# usage: wallpaper-set.sh <файл>
set -uo pipefail

wall="${1:-}"
if [ -z "$wall" ] || [ ! -f "$wall" ]; then
    echo "usage: wallpaper-set.sh <файл>" >&2
    exit 1
fi
wall="$(readlink -f "$wall")"

STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/kiroshi"
mkdir -p "$STATE_DIR"
printf '%s\n' "$wall" > "$STATE_DIR/wallpaper"

# демон обоев
if ! pgrep -x hyprpaper >/dev/null 2>&1; then
    setsid hyprpaper >/dev/null 2>&1 &
    # ждём, пока демон поднимется и начнёт отвечать на IPC
    for _ in 1 2 3 4 5 6 7 8 9 10; do
        if pgrep -x hyprpaper >/dev/null 2>&1 \
            && hyprctl hyprpaper listactive >/dev/null 2>&1; then
            break
        fi
        sleep 0.2
    done
fi

# список мониторов
if command -v jq >/dev/null 2>&1; then
    mapfile -t monitors < <(hyprctl monitors -j 2>/dev/null | jq -r '.[].name')
else
    mapfile -t monitors < <(hyprctl monitors 2>/dev/null | awk '/^Monitor/{print $2}')
fi

for monitor in "${monitors[@]}"; do
    hyprctl hyprpaper wallpaper "$monitor,$wall" >/dev/null 2>&1 || true
done

# чтобы оболочка знала, что именно стоит (см. Wallpaper.qml)
printf '%s\n' "$wall"
