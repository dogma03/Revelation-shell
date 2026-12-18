#!/usr/bin/env bash
# Preview returns a small JPEG as a data URL; apply streams a full-size PNG.
set -euo pipefail
kind=$1 image=$2 effect=$3 strength=$4
[[ $strength =~ ^([0-9]|[1-9][0-9]|100)$ ]] || exit 2
args=('-[0]' -auto-orient)
case $kind in
    preview) args+=(-thumbnail '480x240>') ;;
    apply) ;;
    *) exit 2 ;;
esac
case $effect in
    none) ;;
    dim) args+=(-fill black -colorize "$strength%") ;;
    mono) args+=(-modulate "100,$((100 - strength)),100") ;;
    negative|sepia)
        if [[ $effect == negative ]]; then transform=(-channel RGB -negate +channel)
        else transform=(-sepia-tone 80%); fi
        if (( strength == 100 )); then
            args+=("${transform[@]}")
        elif (( strength > 0 )); then
            args+=('(' +clone "${transform[@]}" ')' -define "compose:args=$strength"
                   -compose Blend -composite)
        fi ;;
    blur)
        if (( strength > 0 )); then
            args+=(-blur "0x%[fx:max(w,h)*$strength/8000]")
        fi ;;
    cyan|amber|violet)
        case $effect in
            cyan) tint='#31caca' ;;
            amber) tint='#f2ad53' ;;
            violet) tint='#a576e3' ;;
        esac
        args+=(-fill "$tint" -colorize "$((strength * 3 / 4))%") ;;
    *) exit 2 ;;
esac
if [[ ${5:-plain} == ascii ]]; then
    if [[ $kind == preview ]]; then
        printf 'data:image/jpeg;base64,'
        magick "${args[@]}" png:- < "$image" | python3 "$(dirname "$0")/wallpaper-ascii.py" /dev/stdin | magick png:- -quality 82 jpeg:- | base64 -w0
    else
        magick "${args[@]}" png:- < "$image" | python3 "$(dirname "$0")/wallpaper-ascii.py" /dev/stdin
    fi
elif [[ $kind == preview ]]; then
    printf 'data:image/jpeg;base64,'
    magick "${args[@]}" -quality 82 jpeg:- < "$image" | base64 -w0
else
    magick "${args[@]}" png:- < "$image"
fi
