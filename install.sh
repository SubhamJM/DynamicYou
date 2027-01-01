#!/usr/bin/env bash
set -euo pipefail
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
if ! command -v python3 >/dev/null; then
    deps=1
    preview=0
    for flag in "$@"; do
        case "$flag" in
            --deps|--install|-i) deps=1 ;;
            --no-deps) deps=0 ;;
            --dry-run|--doctor|--plan|--profile|--profile=*|--json|--rollback|--help|-h) preview=1 ;;
        esac
    done
    if (( EUID == 0 || ! deps || preview )) || [[ ! -f /etc/arch-release ]] ||
        ! command -v pacman >/dev/null || ! command -v sudo >/dev/null; then
        printf 'Python 3 is required to run the installer. Install it using your package manager.\n' >&2
        exit 1
    fi
    sudo pacman -S --needed --noconfirm python
fi
exec python3 -B "$root/scripts/install.py" "$@"
