#!/usr/bin/env bash
# Сейчас играет: любой MPRIS-плеер (mpv, vlc, firefox, chrom*).
# Печатает: media <status>|<artist>|<title>   либо  media none
while :; do
  if command -v playerctl >/dev/null 2>&1 && playerctl status >/dev/null 2>&1; then
    # если плееров несколько — берём тот, что играет
    player=""
    for candidate in $(playerctl -l 2>/dev/null); do
      if [ "$(playerctl -p "$candidate" status 2>/dev/null)" = "Playing" ]; then
        player="$candidate"
        break
      fi
    done
    [ -z "$player" ] && player="$(playerctl -l 2>/dev/null | head -n1)"

    status="$(playerctl -p "$player" status 2>/dev/null)"
    artist="$(playerctl -p "$player" metadata artist 2>/dev/null)"
    title="$(playerctl -p "$player" metadata title 2>/dev/null)"
    echo "media ${status}|${artist}|${title}"
  else
    echo "media none"
  fi
  sleep 2
done
