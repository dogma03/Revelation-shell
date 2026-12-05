#!/usr/bin/env bash
# Применить обои и палитру pywal в Mango или Hyprland.
# usage: wallpaper-set.sh <файл>
set -euo pipefail

wall="${1:-}"
if [ -z "$wall" ] || [ ! -f "$wall" ]; then
    echo "usage: wallpaper-set.sh <файл>" >&2
    exit 1
fi
wall="$(readlink -f "$wall")"

STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/kiroshi"
mkdir -p "$STATE_DIR"
# Serialize menu selections and startup restore, including across shell instances.
exec 9>"$STATE_DIR/wallpaper.lock"
flock 9
command -v wal >/dev/null || { echo "Kiroshi: требуется pywal (wal)" >&2; exit 1; }

preset="${2:-}"
if [[ -z $preset && -s "$STATE_DIR/wallpaper-preset" ]]; then
    IFS= read -r preset < "$STATE_DIR/wallpaper-preset"
fi
preset="${preset:-Auto}"
work=$(mktemp -d "$STATE_DIR/palette.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
helper="$(dirname "$(readlink -f "$0")")/../kiroshi-palette"
"$helper" "$wall" "$preset" > "$work/theme.json"
# Keep the original as the source for the palette and the wallpaper browser.
effect=none strength=45 slot=0
if [[ -s "$STATE_DIR/wallpaper-filter" ]]; then
    read -r effect strength slot < "$STATE_DIR/wallpaper-filter"
fi
effect="${3:-$effect}"
strength="${4:-$strength}"
display="$wall"
if [[ $effect != none && $strength != 0 ]]; then
    if [[ $slot == 1 ]]; then slot=0; else slot=1; fi
    display="$STATE_DIR/filtered-$slot.png"
    bash "$(dirname "$helper")/scripts/wallpaper-render.sh" apply "$wall" "$effect" "$strength" > "$work/image.png"
    mv -f -- "$work/image.png" "$display"
fi
desktop="${XDG_CURRENT_DESKTOP:-}"
mango=false
if [[ -n ${MANGO_INSTANCE_SIGNATURE:-} || :${desktop,,}: == *:mango:* ]]; then mango=true; fi
if "$mango"; then
    # pywal16 uses the Wayland wallpaper setter and exports the user's templates.
    wal -q -i "$display" --theme "$work/theme.json"
else

    # демон обоев
    if ! pgrep -x hyprpaper >/dev/null 2>&1; then
        setsid hyprpaper 9>&- >/dev/null 2>&1 &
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

    ((${#monitors[@]})) || { echo "Kiroshi: Hyprland не сообщил мониторы" >&2; exit 1; }
    for monitor in "${monitors[@]}"; do
        hyprctl hyprpaper wallpaper "$monitor,$display" >/dev/null
    done
    wal -q -n -i "$display" --theme "$work/theme.json"
fi

printf '%s\n' "$preset" > "$work/preset"
mv -f -- "$work/preset" "$STATE_DIR/wallpaper-preset"
printf '%s %s %s\n' "$effect" "$strength" "$slot" > "$work/filter"
mv -f -- "$work/filter" "$STATE_DIR/wallpaper-filter"
tmp="$work/wallpaper"
printf '%s\n' "$wall" > "$tmp"
mv -f -- "$tmp" "$STATE_DIR/wallpaper"
printf '%s\n' "$wall"
if "$mango"; then
    mmsg dispatch reload_config >&2 || echo "Kiroshi: не удалось перечитать цвета Mango" >&2
fi
