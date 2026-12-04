#!/usr/bin/env bash

# Clear library overrides
unset LD_LIBRARY_PATH
unset LD_PRELOAD

STATE_DIR="$HOME/.local/state/quickshell"
STATE_FILE="$STATE_DIR/recorder-state.json"
CACHE_DIR="$HOME/.cache/quickshell/recorder_thumbs"
VIDEOS_DIR="${REC_VIDEOS_DIR:-$HOME/Videos}"
DRAFT_DIR="$STATE_DIR/recording-drafts"

mkdir -p "$STATE_DIR" "$CACHE_DIR" "$VIDEOS_DIR" "$DRAFT_DIR"
chmod 700 "$DRAFT_DIR"

# Initialize state file if missing
if [[ ! -f "$STATE_FILE" ]]; then
    echo '{"active":false,"paused":false,"seconds":0,"file":"","last":null,"mixModules":[]}' > "$STATE_FILE"
fi

get_state() {
    local key="$1"
    jq -r "$key" "$STATE_FILE" 2>/dev/null
}

set_state() (
    flock -x 8
    local filter="$1" tmp
    tmp=$(mktemp "${STATE_FILE}.XXXXXX") || exit 1
    if jq "$filter" "$STATE_FILE" > "$tmp"; then
        mv "$tmp" "$STATE_FILE"
    else
        rm -f "$tmp"
        exit 1
    fi
) 8>"$STATE_DIR/recorder-state.lock"

start_timer() {
    (
        while pgrep -x wf-recorder > /dev/null; do
            sleep 1
            if [[ "$(get_state '.active')" == "true" && "$(get_state '.paused')" != "true" ]]; then
                set_state '.seconds = (.seconds + 1)'
            fi
        done
    ) </dev/null &>/dev/null &
    disown
}

get_active_monitor() {
    local active
    active=$(hyprctl monitors -j 2>/dev/null | jq -r '.[] | select(.focused == true) | .name' 2>/dev/null)
    if [[ -z "$active" || "$active" == "null" ]]; then
        active=$(hyprctl monitors -j 2>/dev/null | jq -r '.[0].name' 2>/dev/null)
    fi
    echo "${active:-eDP-1}"
}

# Auto-detect best video encoder
get_encoder_opts() {
    # Test VAAPI hardware acceleration first
    if [[ -e /dev/dri/renderD128 ]] && ffmpeg -encoders 2>/dev/null | grep -q "h264_vaapi"; then
        # Check if VAAPI actually encodes without error
        if ffmpeg -y -v error -init_hw_device vaapi=va:/dev/dri/renderD128 -filter_hw_device va \
            -f lavfi -i testsrc=size=128x128:rate=1 -frames:v 1 -vf format=nv12,hwupload \
            -c:v h264_vaapi -f null - &>/dev/null; then
            echo "-c h264_vaapi -d /dev/dri/renderD128"
            return
        fi
    fi
    # Fallback to high-performance CPU x264
    echo "-c libx264 -p preset=ultrafast -p crf=22"
}

generate_last_metadata() {
    local newest="${1:-}"
    if [[ -z "$newest" ]]; then
    newest=$(find "$VIDEOS_DIR" -maxdepth 1 -type f \( -iname '*.mp4' -o -iname '*.mkv' -o -iname '*.webm' \) -printf '%T@\t%p\n' 2>/dev/null | sort -nr | head -n 1 | cut -f2-)
    fi
    if [[ -z "$newest" || ! -f "$newest" ]]; then
        echo 'null'
        return
    fi

    local fname
    fname=$(basename "$newest")
    local mtime
    mtime=$(stat -c %Y "$newest" 2>/dev/null || echo 0)
    local size
    size=$(stat -c %s "$newest" 2>/dev/null || echo 0)
    local hash
    hash=$(printf '%s:%s' "$newest" "$mtime" | md5sum | cut -c1-16)
    local thumb="$CACHE_DIR/${hash}.jpg"

    if [[ ! -s "$thumb" ]]; then
        ffmpeg -y -v error -ss 00:00:01 -i "$newest" -vframes 1 -vf "scale=320:-1" -q:v 3 "$thumb" &>/dev/null || rm -f "$thumb"
        if [[ ! -s "$thumb" ]]; then
            ffmpeg -y -v error -i "$newest" -vframes 1 -vf "scale=320:-1" -q:v 3 "$thumb" &>/dev/null || rm -f "$thumb"
        fi
    fi

    local dur thumb_out=""
    [[ -s "$thumb" ]] && thumb_out="$thumb"
    dur=$(ffprobe -v error -show_entries format=duration -of csv=p=0 "$newest" 2>/dev/null | awk '{if ($1+0 > 0) printf "%d", $1 + 0.5; else print 0}')
    dur=${dur:-0}

    jq -n \
        --arg path "$newest" \
        --arg name "$fname" \
        --arg thumb "$thumb_out" \
        --argjson duration "$dur" \
        --argjson size "$size" \
        --argjson mtime "$mtime" \
        '{path: $path, name: $name, thumb: $thumb, duration: $duration, size: $size, mtime: $mtime}'
}

cleanup_mix_modules() {
    local ids
    ids=$(jq -r '.mixModules[]? // empty' "$STATE_FILE" 2>/dev/null)
    if [[ -n "$ids" ]]; then
        while IFS= read -r mid; do
            [[ "$mid" =~ ^[0-9]+$ ]] && pactl unload-module "$mid" &>/dev/null || true
        done <<< "$ids"
        set_state '.mixModules = []'
    fi
}

pending_path() {
    local path
    path=$(get_state '.pending // empty')
    [[ "$path" == "$DRAFT_DIR/"* && -f "$path" ]] && printf '%s' "$path"
}

save_pending() {
    local path dest
    path=$(pending_path) || return 1
    dest="$VIDEOS_DIR/$(basename "$path")"
    [[ ! -e "$dest" ]] || dest="$VIDEOS_DIR/recording_$(date +%Y%m%d_%H%M%S_%N).mp4"
    mv -- "$path" "$dest" || return 1
    set_state '.active = false | .paused = false | .seconds = 0 | .file = "" | .pending = null'
    notify-send "Recording Saved" "$(basename "$dest")" -a 'Screen Recorder' -i video-x-generic &
}

# ── Action Dispatcher ────────────────────────────────────────────────────────

case "$1" in
    --status)
        if pgrep -x wf-recorder > /dev/null; then
            jq '.active = true' "$STATE_FILE"
        else
            set_state '.active = false | .paused = false | .seconds = 0'
            jq '.' "$STATE_FILE"
        fi
        exit 0
        ;;

    --last)
        generate_last_metadata
        exit 0
        ;;

    --pause)
        if pgrep -x wf-recorder > /dev/null; then
            if [[ "$(get_state '.paused')" == "true" ]]; then
                pkill -CONT -x wf-recorder
                set_state '.paused = false'
                notify-send "Recording Resumed" "Screen capture is continuing" -a 'Screen Recorder' -i media-playback-start
            else
                pkill -STOP -x wf-recorder
                set_state '.paused = true'
                notify-send "Recording Paused" "Screen capture is currently paused" -a 'Screen Recorder' -i media-playback-pause
            fi
        fi
        exit 0
        ;;

    --pending)
        path=$(pending_path) && generate_last_metadata "$path" || echo null
        exit 0
        ;;
    --save-pending)
        save_pending
        exit $?
        ;;
    --discard-pending)
        path=$(pending_path) || exit 1
        rm -- "$path" || exit 1
        set_state '.pending = null'
        exit $?
        ;;
    --stop|--stop-only)
        # Resume paused capture before SIGINT so the encoder can finalize the file.
        if pgrep -x wf-recorder > /dev/null; then
            pkill -CONT -x wf-recorder 2>/dev/null
            pkill -INT -x wf-recorder 2>/dev/null
            for ((attempt = 0; attempt < 150; attempt++)); do
                pgrep -x wf-recorder > /dev/null || break
                sleep 0.04
            done
            if pgrep -x wf-recorder > /dev/null; then
                echo "Recorder is still finalizing; try again shortly." >&2
                exit 1
            fi
        fi
        path=$(get_state '.file // empty')
        cleanup_mix_modules
        if [[ -n "$path" && -f "$path" ]]; then
            # Also support a capture started by the older version of this script.
            if [[ "$path" != "$DRAFT_DIR/"* ]]; then
                draft="$DRAFT_DIR/recording_$(date +%Y%m%d_%H%M%S_%N).mp4"
                mv -- "$path" "$draft" || exit 1
                path="$draft"
            fi
            quoted=$(jq -Rn --arg path "$path" '$path')
            set_state ".active = false | .paused = false | .seconds = 0 | .file = \"\" | .pending = $quoted"
        else
            set_state '.active = false | .paused = false | .seconds = 0'
        fi
        if [[ "$1" == "--stop" ]] && pending_path > /dev/null; then
            save_pending || exit 1
        fi
        exit 0
        ;;

    --screenshot-region)
        FILE="$HOME/Pictures/Screenshots/Screenshot_$(date +%Y%m%d_%H%M%S).png"
        mkdir -p "$(dirname "$FILE")"
        GEOM=$(slurp 2>/dev/null)
        if [[ -n "$GEOM" ]]; then
            grim -g "$GEOM" "$FILE"
            wl-copy < "$FILE"
            notify-send "Screenshot Saved" "Copied region to clipboard and saved to Screenshots" -a 'Screen Recorder' -i camera-photo
        fi
        exit 0
        ;;

    --screenshot-full)
        FILE="$HOME/Pictures/Screenshots/Screenshot_$(date +%Y%m%d_%H%M%S).png"
        mkdir -p "$(dirname "$FILE")"
        grim "$FILE"
        wl-copy < "$FILE"
        notify-send "Screenshot Saved" "Copied full screen to clipboard and saved to Screenshots" -a 'Screen Recorder' -i camera-photo
        exit 0
        ;;
esac

# If already recording and invoked without arguments, stop recording
if pgrep -x wf-recorder > /dev/null; then
    exec "$0" --stop
fi

if pending_path > /dev/null; then
    notify-send "Recording waiting" "Save or discard the stopped recording before starting another." -a 'Screen Recorder'
    exit 1
fi

# ── Start Recording ──────────────────────────────────────────────────────────

REGION_MODE=false
SOUND_SYS=false
SOUND_MIC=false

for arg in "$@"; do
    case "$arg" in
        --region) REGION_MODE=true ;;
        --sound) SOUND_SYS=true ;;
        --mic) SOUND_MIC=true ;;
    esac
done

OUT_FILE="$DRAFT_DIR/recording_$(date +%Y%m%d_%H%M%S_%N).mp4"
AUDIO_FLAGS=()
MIX_MODULES=()

resolve_sink_monitor() {
    local sink mon
    sink=$(pactl get-default-sink 2>/dev/null || true)
    [[ -n "$sink" ]] || return 1
    mon="${sink}.monitor"
    pactl list short sources 2>/dev/null | awk '{print $2}' | grep -qxF "$mon" || return 1
    printf '%s' "$mon"
}

resolve_mic_source() {
    local src
    src=$(pactl get-default-source 2>/dev/null || true)
    if [[ -z "$src" || "$src" == *.monitor ]]; then
        src=$(pactl list short sources 2>/dev/null | awk '$2 !~ /\.monitor$/ {print $2; exit}')
    fi
    [[ -n "$src" ]] || return 1
    printf '%s' "$src"
}

setup_audio_capture() {
    local mon="" mic="" m_sink="" m_lb1="" m_lb2=""
    [[ "$SOUND_SYS" == "true" ]] && mon=$(resolve_sink_monitor || true)
    [[ "$SOUND_MIC" == "true" ]] && mic=$(resolve_mic_source || true)

    if [[ -n "$mon" && -n "$mic" ]]; then
        m_sink=$(pactl load-module module-null-sink sink_name=qs_rec_mix sink_properties=device.description=Quickshell_Record_Mix 2>/dev/null || true)
        if [[ "$m_sink" =~ ^[0-9]+$ ]]; then
            m_lb1=$(pactl load-module module-loopback source="$mon" sink=qs_rec_mix latency_msec=20 2>/dev/null || true)
            m_lb2=$(pactl load-module module-loopback source="$mic" sink=qs_rec_mix latency_msec=20 2>/dev/null || true)
            MIX_MODULES=("$m_sink")
            [[ "$m_lb1" =~ ^[0-9]+$ ]] && MIX_MODULES+=("$m_lb1")
            [[ "$m_lb2" =~ ^[0-9]+$ ]] && MIX_MODULES+=("$m_lb2")
            AUDIO_FLAGS+=("-aqs_rec_mix.monitor")
            return
        fi
    fi

    if [[ -n "$mon" ]]; then
        AUDIO_FLAGS+=("-a${mon}")
    elif [[ -n "$mic" ]]; then
        AUDIO_FLAGS+=("-a${mic}")
    fi
}

if [[ "$SOUND_SYS" == "true" || "$SOUND_MIC" == "true" ]]; then
    setup_audio_capture
fi

MIX_JSON="[]"
if ((${#MIX_MODULES[@]} > 0)); then
    MIX_JSON=$(printf '%s\n' "${MIX_MODULES[@]}" | jq -R . | jq -s .)
fi

ENCODER_FLAGS=($(get_encoder_opts))

if [[ "$REGION_MODE" == "true" ]]; then
    GEOM=$(slurp 2>/dev/null)
    if [[ -z "$GEOM" ]]; then
        # User pressed Escape or cancelled slurp
        for mid in "${MIX_MODULES[@]}"; do
            [[ "$mid" =~ ^[0-9]+$ ]] && pactl unload-module "$mid" &>/dev/null || true
        done
        exit 0
    fi
    set_state ".active = true | .paused = false | .seconds = 0 | .file = \"$OUT_FILE\" | .mixModules = $MIX_JSON"
    wf-recorder "${AUDIO_FLAGS[@]}" "${ENCODER_FLAGS[@]}" -g "$GEOM" -f "$OUT_FILE" </dev/null &>/tmp/wf-recorder.log &
    disown
else
    MONITOR=$(get_active_monitor)
    set_state ".active = true | .paused = false | .seconds = 0 | .file = \"$OUT_FILE\" | .mixModules = $MIX_JSON"
    wf-recorder "${AUDIO_FLAGS[@]}" "${ENCODER_FLAGS[@]}" -o "$MONITOR" -f "$OUT_FILE" </dev/null &>/tmp/wf-recorder.log &
    disown
fi

start_timer
notify-send "Recording Started" "Press Notch Record or Super to stop" -a 'Screen Recorder' -i media-record
exit 0
