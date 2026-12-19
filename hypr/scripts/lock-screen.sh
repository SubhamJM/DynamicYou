#!/usr/bin/env bash
if qs ipc call lock lock >/dev/null 2>&1; then
    exit 0
fi
if command -v hyprlock >/dev/null; then
    exec hyprlock
fi
notify-send 'Dynamic You' 'Lock screen requires Quickshell or hyprlock.'
exit 1
