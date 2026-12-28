#!/bin/sh
# Replace this process with SongRec so closing the island stops capture directly.
fail() {
    printf '%s\n' "$1"
    exit 1
}
command -v songrec >/dev/null || fail "Install SongRec to identify music."
command -v pactl >/dev/null || fail "Install libpulse to select an audio source."
case "$1" in
    output) sink=$(pactl get-default-sink) || fail "No audio output available."
            source="$sink.monitor" ;;
    mic) source=$(pactl get-default-source) || fail "No microphone available."
         case "$source" in *.monitor) fail "Select a microphone in audio settings." ;; esac ;;
    *) fail "Choose an audio source." ;;
esac
[ -n "$source" ] && pactl list short sources | cut -f2 | grep -Fxq -- "$source" ||
    fail "Source unavailable. Check your audio settings."
# Pass the exact validated input to the live meter, keeping stdout as SongRec JSON.
printf 'meter-source=%s\n' "$source" >&2
exec songrec recognize --json --audio-device "$source"
