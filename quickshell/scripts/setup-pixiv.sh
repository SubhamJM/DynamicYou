#!/usr/bin/env bash
set -euo pipefail
env_dir="$HOME/.local/share/dynamic-you/pixiv-env"
packages=(pixivpy3==3.7.5 'requests>=2.32,<3' 'keyring>=25,<26' 'Pillow>=11,<14')
if command -v uv >/dev/null; then
    if [[ ! -x "$env_dir/bin/python" ]]; then
        uv venv --python /usr/bin/python3 "$env_dir"
    fi
    uv pip install --python "$env_dir/bin/python" "${packages[@]}"
else
    python3 -m venv "$env_dir"
    "$env_dir/bin/python" -m pip install "${packages[@]}"
fi
"$env_dir/bin/python" -c 'import keyring, requests, PIL, pixivpy3'
