#!/usr/bin/env bash
# Record local versions for comparison on a fresh Arch installation.
set -euo pipefail
umask 077
repo=$(cd -- "$(dirname -- "$0")/.." && pwd)
state=${XDG_STATE_HOME:-"$HOME/.local/state"}/dynamic-you/snapshots
mkdir -p "$state"
out=$(mktemp -d "$state/$(date +%Y%m%d-%H%M%S)-XXXX")
pacman -Q > "$out/versions.txt"
pacman -Qqen > "$out/explicit-repo.txt"
pacman -Qqem > "$out/explicit-foreign.txt" || [[ $? == 1 && ! -s "$out/explicit-foreign.txt" ]]
git -C "$repo" rev-parse HEAD > "$out/revision.txt"
git -C "$repo" status --short > "$out/working-tree.txt"
config=${XDG_CONFIG_HOME:-"$HOME/.config"}
for file in nvim/nvim-pack-lock.json dynamic-you/install.json; do
    if [[ -f "$config/$file" ]]; then
        cp "$config/$file" "$out/"
    fi
done
printf '%s\n' "$out"
