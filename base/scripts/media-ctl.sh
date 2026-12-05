#!/usr/bin/env bash
# Управление активным MPRIS-плеером: media-ctl.sh play-pause|next|previous
action="${1:-play-pause}"

player=""
for candidate in $(playerctl -l 2>/dev/null); do
  if [ "$(playerctl -p "$candidate" status 2>/dev/null)" = "Playing" ]; then
    player="$candidate"
    break
  fi
done
[ -z "$player" ] && player="$(playerctl -l 2>/dev/null | head -n1)"

if [ -n "$player" ]; then
  playerctl -p "$player" "$action" >/dev/null 2>&1
fi
