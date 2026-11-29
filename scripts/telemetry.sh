#!/usr/bin/env bash
# Печатает строки для бара:  telemetry <cpu%> <mem%> <bat%> <charging 0|1>
# bat = -1, если батареи нет (десктоп).
# usage: telemetry.sh [interval_seconds]
interval="${1:-2}"

prev_total=0
prev_idle=0
bat_path="$(ls -d /sys/class/power_supply/BAT* 2>/dev/null | head -n1)"

while :; do
  read -r total idle < <(awk '/^cpu /{ idle = $5 + $6; total = 0;
                                  for (i = 2; i <= NF; i++) total += $i;
                                  print total " " idle }' /proc/stat)

  dtotal=$(( total - prev_total ))
  didle=$(( idle - prev_idle ))
  cpu=0
  if [ "$dtotal" -gt 0 ]; then
    cpu=$(( (100 * (dtotal - didle)) / dtotal ))
  fi
  prev_total=$total
  prev_idle=$idle

  mem=$(awk '/^MemTotal:/{t=$2} /^MemAvailable:/{a=$2}
             END{ if (t > 0) printf "%d", (100 * (t - a)) / t; else print 0 }' /proc/meminfo)

  bat=-1
  chg=0
  if [ -n "$bat_path" ] && [ -r "$bat_path/capacity" ]; then
    bat=$(cat "$bat_path/capacity")
    status=$(cat "$bat_path/status" 2>/dev/null)
    if [ "$status" = "Charging" ] || [ "$status" = "Full" ]; then
      chg=1
    fi
  fi

  echo "telemetry $cpu $mem $bat $chg $(cut -d. -f1 /proc/uptime)"
  sleep "$interval"
done
