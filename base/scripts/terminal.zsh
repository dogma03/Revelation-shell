# Sourced explicitly by the optional Revelation block in .zshrc.
[[ -o interactive ]] || return 0
zmodload zsh/datetime || return 0
autoload -Uz add-zsh-hook
typeset -gF _revelation_start=0

_revelation_preexec() {
    _revelation_start=$EPOCHREALTIME
}

_revelation_precmd() {
    local result=$?
    emulate -L zsh
    (( _revelation_start > 0 )) || return 0
    local -i elapsed=$(( EPOCHREALTIME - _revelation_start ))
    _revelation_start=0
    (( elapsed >= 5 )) || return 0
    local cfg="${XDG_CONFIG_HOME:-$HOME/.config}" threshold
    [[ -f "$cfg/kiroshi-terminal-seconds" ]] || return 0
    IFS= read -r threshold < "$cfg/kiroshi-terminal-seconds" || return 0
    [[ "$threshold" == <5-3600> ]] || return 0
    if (( elapsed >= threshold )); then
        # Only numbers reach the helper. No command line, paths or output.
        command python3 -I "$cfg/quickshell/kiroshi/scripts/terminal-notify.py" emit "$elapsed" "$result" </dev/null >/dev/null 2>&1 &!
    fi
    return 0
}

add-zsh-hook preexec _revelation_preexec
add-zsh-hook precmd _revelation_precmd
