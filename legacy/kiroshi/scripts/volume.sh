#!/usr/bin/env bash
# Громкость дефолтного sink'а через wpctl (pipewire).
# Печатает: vol <процент> <muted 0|1>
while :; do
  out="$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null)"
  if [ -z "$out" ]; then
    echo "vol -1 0"
  else
    pct="$(awk '{ printf "%d", $2 * 100 }' <<<"$out")"
    muted=0
    case "$out" in *MUTED*) muted=1 ;; esac
    echo "vol $pct $muted"
  fi
  sleep 1
done
