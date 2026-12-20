#!/usr/bin/env bash
set -euo pipefail

# Clear any lingering screenshot preview/island before a new capture starts.
qs ipc call notch dismissScreenshotIsland >/dev/null 2>&1 || true

open_studio() {
    local monitor runtime frozen reply
    monitor=$(hyprctl monitors -j | jq -r '[.[] | select(.focused) | .name][0] // .[0].name // empty') || return 1
    [[ -n $monitor ]] || return 1
    runtime="${XDG_RUNTIME_DIR:-/tmp}/dynamic-you-snip"
    mkdir -p -m 700 "$runtime" || return 1
    frozen=$(mktemp "$runtime/frozen-XXXXXXXX.png") || return 1
    if grim -l 0 -o "$monitor" "$frozen" && reply=$(qs ipc call notch showSnip "$frozen" "$monitor"); then
        if [[ $reply == OK ]]; then
            return 0
        fi
        rm -f -- "$frozen"
        # A second key press must not open another picker above the active one.
        [[ $reply == BUSY ]]
        return
    fi
    rm -f -- "$frozen"
    return 1
}

if [[ ${1:-} == snip ]]; then
    open_studio
    exit
fi

save_dir="${XDG_SCREENSHOTS_DIR:-$HOME/Pictures/Screenshots}"
mkdir -p "$save_dir"
file="$save_dir/Screenshot_$(date +%Y%m%d_%H%M%S_%N).png"

case "${1:-area}" in
    screen|full)
        grim "$file"
        ;;
    active|window)
        geometry=$(hyprctl -j activewindow | jq -er 'select(.at and .size) | "\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"')
        grim -g "$geometry" "$file"
        ;;
    hub|area)
        if open_studio; then exit 0; fi
        geometry=$(slurp </dev/null) || exit 0
        [[ -n $geometry ]] || exit 0
        sleep 0.1
        grim -g "$geometry" "$file"
        ;;
    *)
        printf 'Unknown screenshot mode: %s\n' "$1" >&2
        exit 2
        ;;
esac

wl-copy --type image/png < "$file"
if ! qs ipc call notch showScreenshot "$file" >/dev/null 2>&1; then
    notify-send -a 'Dynamic You' 'Screenshot captured' "$file"
fi
