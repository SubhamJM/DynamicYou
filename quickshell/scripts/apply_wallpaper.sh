#!/usr/bin/env bash
set -euo pipefail

selected="${1:?Select a wallpaper}"
source_folder="${3:-$HOME/Pictures/Wallpapers}"
target=$(realpath -e -- "$selected")
source_dir=$(realpath -e -- "$source_folder")
if [[ ! -d "$source_dir" || ! -f "$target" || "$target" != "${source_dir%/}/"* ]]; then
    printf 'Select a file inside the wallpaper source folder\n' >&2
    exit 1
fi
# Preserve the path shown in the picker when the source folder is a symlink.
if [[ -n ${3:-} && "$selected" == /* ]]; then
    target="$selected"
else
    target="${source_folder%/}/${target#"${source_dir%/}/"}"
fi
display="$target"
case "${target,,}" in
    *.mp4|*.webm|*.mkv|*.mov|*.m4v)
        command -v ffmpeg >/dev/null || { printf 'Live wallpapers need ffmpeg\n' >&2; exit 1; }
        cache_dir="${XDG_CACHE_HOME:-$HOME/.cache}/dynamic-you/live-frames"
        mkdir -p "$cache_dir"
        cache_key=$(printf '%s:%s:%s' "$target" "$(stat -c %s "$target")" "$(stat -c %Y "$target")" | sha256sum | cut -c1-24)
        display="$cache_dir/$cache_key.jpg"
        if [[ ! -s "$display" ]]; then
            frame_tmp="$cache_dir/.$cache_key.$$.jpg"
            if ! ffmpeg -v error -y -i "$target" -frames:v 1 -q:v 2 "$frame_tmp" </dev/null; then
                rm -f "$frame_tmp"
                printf 'Could not read a frame from %s\n' "$target" >&2
                exit 1
            fi
            mv -f "$frame_tmp" "$display"
        fi
        ;;
esac

command -v awww >/dev/null || { printf 'awww is not installed\n' >&2; exit 1; }
command -v awww-daemon >/dev/null || { printf 'awww-daemon is not installed\n' >&2; exit 1; }

ensure_awww() {
    if awww query >/dev/null 2>&1; then
        return 0
    fi
    # Scope process check to the current user so another logged-in user's daemon never blocks ours.
    if ! pgrep -u "$UID" -x awww-daemon >/dev/null 2>&1; then
        local runtime="${XDG_RUNTIME_DIR:-/run/user/$UID}"
        local sock="$runtime/${WAYLAND_DISPLAY:-wayland-1}-awww-daemon.sock"
        if [[ -S "$sock" && -O "$sock" ]]; then
            rm -f "$sock"
        fi
        if command -v setsid >/dev/null 2>&1; then
            setsid -f awww-daemon </dev/null >/dev/null 2>&1
        else
            nohup awww-daemon </dev/null >/dev/null 2>&1 &
        fi
    fi
    local attempt
    for ((attempt = 0; attempt < 50; attempt++)); do
        if awww query >/dev/null 2>&1; then
            return 0
        fi
        sleep 0.1
    done
    return 1
}

if ! ensure_awww; then
    printf 'Wallpaper daemon (awww-daemon) did not become ready.\n' >&2
    exit 1
fi

transition="${2:-simple}"
if [[ $transition == random ]]; then
    transitions=(simple fade left right top bottom wipe wave outer)
    transition="${transitions[RANDOM % ${#transitions[@]}]}"
fi
awww img "$display" --transition-type "$transition" --transition-fps 144
active_dir="${XDG_CONFIG_HOME:-$HOME/.config}/active-theme"
mkdir -p "$active_dir"
ln -sfn -- "$display" "$active_dir/current-wallpaper"
state_tmp=$(mktemp "$active_dir/.current-wallpaper.XXXXXX")
printf '%s\n' "$target" > "$state_tmp"
mv -f "$state_tmp" "$active_dir/current-wallpaper.txt"
