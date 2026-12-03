#!/usr/bin/env bash
# Apply colors without touching the compositor's wallpaper or re-rendering its filter.
set -euo pipefail
state="${XDG_STATE_HOME:-$HOME/.local/state}/kiroshi"
cache="${PYWAL_CACHE_DIR:-${XDG_CACHE_HOME:-$HOME/.cache}/wal}"
mkdir -p "$state"
exec 9>"$state/wallpaper.lock"
flock 9
work=$(mktemp -d "$state/palette.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
display=""
if [[ -s "$cache/wal" ]]; then
    display=$(cat "$cache/wal")
elif [[ -s "$state/wallpaper" ]]; then
    display=$(cat "$state/wallpaper")
    if [[ -s "$state/wallpaper-filter" ]]; then
        read -r effect strength slot < "$state/wallpaper-filter"
        if [[ $effect != none && $strength != 0 ]]; then display="$state/filtered-$slot.png"; fi
    fi
fi
"$(dirname "$0")/../kiroshi-palette" "$display" "$1" > "$work/theme.json"
wal -q -n --theme "$work/theme.json"
printf '%s\n' "$1" > "$work/preset"
mv -f -- "$work/preset" "$state/wallpaper-preset"
desktop="${XDG_CURRENT_DESKTOP:-}"
if [[ -n ${MANGO_INSTANCE_SIGNATURE:-} || :${desktop,,}: == *:mango:* ]]; then
    mmsg dispatch reload_config >&2 || echo "Kiroshi: не удалось перечитать цвета Mango" >&2
fi
