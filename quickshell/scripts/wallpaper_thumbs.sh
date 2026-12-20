#!/usr/bin/env bash
# Generate missing thumbnails fast: trigger skwd-wall-scan for the library,
# and run a parallel fallback cache for custom folders or remaining items.
set -uo pipefail

DIR="${1:-}"
SIZE="680x422"
CACHE_HOME="${XDG_CACHE_HOME:-$HOME/.cache}"
THUMBS="$CACHE_HOME/lucid/wallpaper-thumbs/$SIZE"
LIB_DIR="$(realpath -m "$HOME/Pictures/Wallpapers")"
[[ -d "$DIR" ]] || exit 0
TARGET_DIR="$(realpath -m "$DIR")"

# If the folder lives inside ~/Pictures/Wallpapers, let Skwd's GPU WebP scanner index it too.
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
if [[ "$TARGET_DIR" == "$LIB_DIR" || "$TARGET_DIR" == "$LIB_DIR/"* ]]; then
    python3 "$SCRIPT_DIR/skwd_catalog.py" scan >/dev/null 2>&1 || true
fi

mkdir -p "$THUMBS"
exec 9>"$THUMBS/.lock"
flock -n 9 || exit 0

make_one() {
    local src="$1"
    local size="$2"
    local thumbs="$3"
    local skwd_cache="$4"
    local lib_dir="$5"
    [[ -n "$src" && -f "$src" ]] || return 0

    # Skip if Skwd already has a WebP thumbnail for this library file.
    local resolved
    resolved="$(realpath -m "$src")"
    if [[ "$resolved" == "$lib_dir/"* ]]; then
        local rel="${resolved#"$lib_dir/"}"
        local stem="${rel%.*}"
        stem="${stem//\//--}"
        local sub="thumbs"
        [[ "${src,,}" =~ \.(mp4|webm|mkv|mov|m4v|avi)$ ]] && sub="video-thumbs"
        [[ -s "$skwd_cache/$sub/$stem.webp" ]] && return 0
    fi

    local key
    key="$(stat -c '%i-%s-%Y' -- "$src" 2>/dev/null)" || return 0
    local thumb="$thumbs/$key.jpg"
    [[ -s "$thumb" ]] && return 0
    local tmp="$thumb.$$.$RANDOM.tmp.jpg"
    local low=(nice -n 15)
    if [[ "${src,,}" =~ \.(mp4|webm|mkv|mov|m4v|avi)$ ]]; then
        if command -v ffmpeg &>/dev/null && "${low[@]}" ffmpeg -v error -y -threads 1 -i "$src" -frames:v 1 \
                -vf "scale=${size%x*}:${size#*x}:force_original_aspect_ratio=increase,crop=${size%x*}:${size#*x}" \
                -q:v 3 "$tmp" </dev/null; then
            mv -f "$tmp" "$thumb"
        else
            rm -f "$tmp"
        fi
    elif command -v magick &>/dev/null; then
        if "${low[@]}" env MAGICK_THREAD_LIMIT=1 \
                magick -define jpeg:size=1360x844 "$src[0]" -auto-orient -thumbnail "$size^" \
                -strip -quality 88 "$tmp" 2>/dev/null; then
            mv -f "$tmp" "$thumb"
        else
            rm -f "$tmp"
        fi
    fi
}
export -f make_one

find -H "$DIR" -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' -o -iname '*.avif' -o -iname '*.gif' -o -iname '*.mp4' -o -iname '*.webm' -o -iname '*.mkv' -o -iname '*.mov' -o -iname '*.m4v' \) -print0 \
    | xargs -0 -P 4 -I {} bash -c 'make_one "$1" "$2" "$3" "$4" "$5"' _ {} "$SIZE" "$THUMBS" "$CACHE_HOME/skwd-wall-v2" "$LIB_DIR"

find "$THUMBS" -type f -name '*.jpg' -mtime +120 -delete 2>/dev/null || true
