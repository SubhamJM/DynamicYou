#!/usr/bin/env bash
# Robust Cava runner for Quickshell
# Supports variable bar counts and dynamic pipewire audio streams

BARS="${1:-12}"
METHOD=pipewire
SOURCE=auto

FPS=30
FILTERS=$'noise_reduction = 25\nintegral = 80\ngravity = 90\nmonstercat = 1.2'
if [[ ${2:-} == wings ]]; then
    FPS=60
    FILTERS='noise_reduction = 20'
elif [[ ${2:-} == finder ]]; then
    # The finder always names its source. Never substitute the default input.
    [[ -n ${3:-} && $3 != auto && $3 != *$'\n'* && $3 != *$'\r'* ]] || exit 1
    SOURCE=$3
    METHOD=pulse
    FILTERS='noise_reduction = 15'
fi

# A private config per process keeps concurrent meters independent.
exec setpriv --pdeathsig TERM cava -p /dev/stdin << CAVA_EOF
[general]
framerate = ${FPS}
bars = ${BARS}
autosens = 1
sensitivity = 100
lower_cutoff_freq = 50
higher_cutoff_freq = 12000

[input]
method = ${METHOD}
source = ${SOURCE}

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
