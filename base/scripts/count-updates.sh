#!/usr/bin/env bash
set -uo pipefail
if ! command -v checkupdates >/dev/null; then
    echo missing
    exit 0
fi
export CHECKUPDATES_DB="${XDG_CACHE_HOME:-$HOME/.cache}/kiroshi/checkupdates"
if count=$(checkupdates --nocolor | wc -l); then
    echo "$((count))"
elif [[ $? == 2 ]]; then
    echo 0
else
    echo error
fi
