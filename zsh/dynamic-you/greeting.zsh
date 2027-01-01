# Leave redirected sessions, commands and remote shells quiet.
[[ -t 0 && -t 1 && -z ${ZSH_EXECUTION_STRING-} && -z ${SSH_CONNECTION-} ]] || return 0
_dy_greet() {
    local mode=${DY_GREETING:-auto} pane="${KITTY_PID:-0}:${KITTY_WINDOW_ID-}"
    [[ -z ${KITTY_WINDOW_ID-} || ${DY_GREETED_PANE-} != "$pane" ]] || return 0
    [[ -z ${KITTY_WINDOW_ID-} ]] || export DY_GREETED_PANE=$pane
    [[ $mode != auto ]] || mode=compact
    case $mode in
        compact)
            (( COLUMNS >= 64 && LINES >= 12 )) || return 0
            print -P '%F{153}✦%f  %n%F{146}@%m%f   %F{146}·%f   %D{%a %d %b}  %F{146}%D{%H:%M}%f'
            ;;
        full|always)
            (( $+commands[fastfetch] )) || return 0
            if (( $+commands[krabby] )); then
                krabby random --no-title | fastfetch --logo-type file-raw --logo -
            else
                fastfetch
            fi
            ;;
    esac
}
_dy_greet
unfunction _dy_greet
