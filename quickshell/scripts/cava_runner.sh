#!/usr/bin/env bash
# Robust Cava runner for Quickshell
# Supports variable bar counts and dynamic pipewire audio streams

BARS="${1:-12}"
CONF_FILE="/tmp/dy_cava_$(id -u)_${BARS}.conf"

FPS=30
FILTERS=$'noise_reduction = 25\nintegral = 80\ngravity = 90\nmonstercat = 1.2'
if [[ ${2:-} == wings ]]; then
    FPS=60
    FILTERS='noise_reduction = 20'
fi

cat > "$CONF_FILE" << CAVA_EOF
[general]
framerate = ${FPS}
bars = ${BARS}
autosens = 1
sensitivity = 100
lower_cutoff_freq = 50
higher_cutoff_freq = 12000

[input]
method = pipewire
source = auto

[output]
method = raw
raw_target = /dev/stdout
data_format = ascii
bar_delimiter = 59
channels = mono
mono_option = average

[smoothing]
${FILTERS}
CAVA_EOF

exec setpriv --pdeathsig TERM cava -p "$CONF_FILE" < /dev/null
