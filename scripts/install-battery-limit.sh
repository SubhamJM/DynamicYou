#!/usr/bin/env bash
# Install the root-owned battery helper and reapply the saved limit at boot.
set -euo pipefail
repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
if (( EUID != 0 )); then
    exec sudo bash "$0" "$@"
fi
case "${1:-}" in
    80|100) limit=$1 ;;
    "") limit= ;;
    *) printf 'Usage: %s [80|100]\n' "$0" >&2; exit 2 ;;
esac
install -d -m 0755 /usr/local/libexec /var/lib/dynamic-you
install -m 0755 "$repo/quickshell/scripts/battery_telemetry.py" /usr/local/libexec/dynamic-you-battery
install -m 0644 "$repo/systemd/dynamic-you-battery-limit.service" /etc/systemd/system/dynamic-you-battery-limit.service
if [[ -n "$limit" ]]; then
    /usr/bin/python3 -I /usr/local/libexec/dynamic-you-battery set_threshold "$limit"
fi
systemctl daemon-reload
systemctl enable dynamic-you-battery-limit.service
systemctl restart dynamic-you-battery-limit.service
