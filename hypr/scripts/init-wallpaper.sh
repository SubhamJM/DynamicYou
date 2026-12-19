#!/usr/bin/env bash
set -euo pipefail

config="${XDG_CONFIG_HOME:-$HOME/.config}"
active="$config/active-theme"
library="$HOME/Pictures/Wallpapers"
[[ -d "$library" ]] || exit 0
library_root=$(realpath -e -- "$library")

wallpaper=
saved=
if [[ -f "$active/current-wallpaper.txt" ]]; then
    saved=$(<"$active/current-wallpaper.txt")
fi
for candidate in "$saved" "$active/current-wallpaper"; do
    [[ -f "$candidate" ]] || continue
    resolved=$(realpath -e -- "$candidate") || continue
    if [[ "$resolved" == "$library_root/"* ]]; then
        wallpaper=$resolved
        break
    fi
done
if [[ -z "$wallpaper" ]]; then
    wallpaper=$(find -H "$library" -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' \) -print -quit)
fi
[[ -n "$wallpaper" ]] || exit 0

exec bash "$config/quickshell/scripts/apply_wallpaper.sh" "$wallpaper" none
