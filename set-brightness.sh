#!/bin/bash
# set-brightness.sh — Manually set Jamboard display brightness via ADB
#
# Usage:
#   ./set-brightness.sh <percent>    (0-100)
#   ./set-brightness.sh 50

DEVICE="${JAMBOARD_ADB:-192.168.1.245:5555}"
PCT=${1:?Usage: $0 <percent 0-100>}

if [ "$PCT" -lt 0 ] || [ "$PCT" -gt 100 ] 2>/dev/null; then
    echo "Error: percent must be 0-100" >&2
    exit 1
fi

CHK=$(printf '%02x' $(( PCT ^ 0xE9 )))
PCT_HEX=$(printf '%02x' "$PCT")

adb -s "$DEVICE" shell "printf '\x6E\x51\x86\x03\xF5\xDD\x85\xFE\x${PCT_HEX}\x${CHK}' > /dev/ttyTHS1"

echo "Brightness set to ${PCT}%"
