#!/usr/bin/env bash
# Восстановить обои при старте оболочки.
# Если выбор ещё не делался — поставить случайные из ~/Wallpapers.
set -uo pipefail

here="$(dirname "$(readlink -f "$0")")"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/kiroshi"
state="$STATE_DIR/wallpaper"

if [ -f "$state" ]; then
    saved="$(cat "$state")"
    if [ -n "$saved" ] && [ -f "$saved" ]; then
        exec "$here/wallpaper-set.sh" "$saved"
    fi
fi

first="$(find "$HOME/Wallpapers" -maxdepth 2 -type f \
    \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) \
    2>/dev/null | shuf -n 1)"

[ -n "$first" ] && exec "$here/wallpaper-set.sh" "$first"
