#!/usr/bin/env bash
set -euo pipefail

config="${XDG_CONFIG_HOME:-$HOME/.config}"
active="$config/active-theme"
library="$HOME/Pictures/Wallpapers"
# Restore external picker folders as well as the preset library.
if [[ -s "$active/current-wallpaper.txt" ]]; then
    selected=$(<"$active/current-wallpaper.txt")
    if [[ "$selected" == /* && -f "$selected" ]]; then
        exec bash "$config/quickshell/scripts/apply_wallpaper.sh" "$selected" none "$(dirname "$(realpath -e -- "$selected")")"
    fi
fi
[[ -d "$library" ]] || exit 0
wallpaper=$(realpath -e -- "$active/current-wallpaper" 2>/dev/null || true)
if [[ ! -f "$wallpaper" || "$wallpaper" != "$(realpath -e -- "$library")/"* ]]; then
    wallpaper=$(find -H "$library" -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) -print -quit)
fi
[[ -n "$wallpaper" ]] || exit 0

exec bash "$config/quickshell/scripts/apply_wallpaper.sh" "$wallpaper" none
