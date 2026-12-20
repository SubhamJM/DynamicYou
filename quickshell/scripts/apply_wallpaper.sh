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
# Serialize the renderer handoff and saved state across all picker entry points.
exec 9>"${XDG_RUNTIME_DIR:?}/dynamic-you-wallpaper.lock"
flock -w 35 9
# Keep a still for lock screen, glass and widgets even when Skwd plays video.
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

python3 "$(dirname "$0")/skwd_apply.py" "$target" "${2:-}"
active_dir="${XDG_CONFIG_HOME:-$HOME/.config}/active-theme"
mkdir -p "$active_dir"
ln -sfn -- "$display" "$active_dir/current-wallpaper"
state_tmp=$(mktemp "$active_dir/.current-wallpaper.XXXXXX")
printf '%s\n' "$target" > "$state_tmp"
mv -f "$state_tmp" "$active_dir/current-wallpaper.txt"
