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
    read -r effect strength slot _ < "$STATE_DIR/wallpaper-filter"
fi
effect="${3:-$effect}"
strength="${4:-$strength}"
ascii=plain
if python3 -c 'import json, sys; sys.exit(json.load(open(sys.argv[1])).get("asciiWallpaper") is not True)' "${XDG_CONFIG_HOME:-$HOME/.config}/kiroshi-control.json" >/dev/null 2>&1; then ascii=ascii; fi
display="$wall"
if [[ $ascii == ascii || ( $effect != none && $strength != 0 ) ]]; then
    if [[ $slot == 1 ]]; then slot=0; else slot=1; fi
    display="$STATE_DIR/filtered-$slot.png"
    bash "$(dirname "$helper")/scripts/wallpaper-render.sh" apply "$wall" "$effect" "$strength" "$ascii" > "$work/image.png"
    mv -f -- "$work/image.png" "$display"
fi
desktop="${XDG_CURRENT_DESKTOP:-}"
mango=false
if [[ -n ${MANGO_INSTANCE_SIGNATURE:-} || :${desktop,,}: == *:mango:* ]]; then mango=true; fi
applied=false
if "$mango"; then
    if command -v swaybg >/dev/null && ! command -v swww >/dev/null && ! command -v awww >/dev/null; then
        cache="${PYWAL_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/wal}"
        previous=""
        if [[ -s "$cache/wal" ]]; then previous=$(cat "$cache/wal"); fi
        python3 "$(dirname "$helper")/scripts/swaybg-handoff.py" "$display" "$previous"

    elif [[ $preset == custom:* ]]; then
        "${KIROSHI_PYWAL_PYTHON:-python3}" -c 'from pywal import wallpaper; import sys; wallpaper.change(sys.argv[1])' "$display"
    else
        wal -q -i "$display" --theme "$work/theme.json"
        applied=true
    fi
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
fi
if [[ $preset != custom:* && $applied == false ]]; then
    wal -q -n -i "$display" --theme "$work/theme.json"
fi

python3 "$(dirname "$0")/mango-borders.py" "$work/theme.json" "$preset" || echo "Kiroshi: не удалось обновить рамку MangoWM" >&2
if [[ $preset == custom:* ]]; then mv -f -- "$work/theme.json" "$STATE_DIR/interface-colors.json"; fi
printf '%s\n' "$preset" > "$work/preset"
mv -f -- "$work/preset" "$STATE_DIR/wallpaper-preset"
printf '%s %s %s %s\n' "$effect" "$strength" "$slot" "$ascii" > "$work/filter"
mv -f -- "$work/filter" "$STATE_DIR/wallpaper-filter"
tmp="$work/wallpaper"
printf '%s\n' "$wall" > "$tmp"
mv -f -- "$tmp" "$STATE_DIR/wallpaper"
printf '%s\n' "$wall"
