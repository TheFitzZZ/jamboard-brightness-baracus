#!/system/bin/sh
# jamboard-brightness: Auto-dim daemon for Google Jamboard on LineageOS
#
# Controls the MStar display scaler backlight via UART.
# Dims the display after a configurable idle timeout and restores
# brightness on touch/user activity.
#
# Usage: Push to device and run:
#   adb push auto-dim.sh /data/local/tmp/auto-dim.sh
#   adb shell chmod 755 /data/local/tmp/auto-dim.sh
#   adb shell nohup /data/local/tmp/auto-dim.sh &
#
# Requires root (adb root) for UART access.

# --- Configuration ---
UART="/dev/ttyTHS1"
IDLE_TIMEOUT=${IDLE_TIMEOUT:-60}        # seconds before dimming
BRIGHT_PCT=${BRIGHT_PCT:-90}            # active brightness (0-100)
DIM_PCT=${DIM_PCT:-1}                   # idle brightness (0-100)
POLL_INTERVAL=${POLL_INTERVAL:-3}       # seconds between checks

# --- UART Protocol ---
# MStar scaler set-brightness command (10 bytes, 9600 baud):
#   6E 51 86 03 F5 DD 85 FE <pct> <pct XOR E9>
#
# pct = 0x00-0x64 (0-100%)
# Reverse-engineered from stock scalerdaemon binary.

HEADER=$(printf '\x6E\x51\x86\x03\xF5\xDD\x85\xFE')

send_brightness() {
    _pct=$1
    # Calculate checksum: pct XOR 0xE9
    _chk=$(( _pct ^ 0xE9 ))
    # Format as hex bytes and send
    printf '%s' "$HEADER" > "$UART"
    printf "\\x$(printf '%02x' "$_pct")\\x$(printf '%02x' "$_chk")" > "$UART"
}

get_idle_seconds() {
    _last=$(dumpsys power 2>/dev/null | grep 'mLastUserActivityTime' | head -1 | sed 's/.*=//;s/[^0-9]//g')
    _now=$(awk '{printf "%.0f", $1 * 1000}' /proc/uptime)
    if [ -n "$_last" ] && [ -n "$_now" ]; then
        echo $(( (_now - _last) / 1000 ))
    else
        echo 0
    fi
}

# --- Init ---
stty -F "$UART" 9600 raw -echo 2>/dev/null || {
    echo "ERROR: Cannot configure $UART. Is the device connected and rooted?" >&2
    exit 1
}

echo "jamboard-brightness: starting (bright=${BRIGHT_PCT}% dim=${DIM_PCT}% timeout=${IDLE_TIMEOUT}s)"

is_dimmed=0
send_brightness "$BRIGHT_PCT"

# --- Main Loop ---
while true; do
    idle=$(get_idle_seconds)

    if [ "$idle" -ge "$IDLE_TIMEOUT" ]; then
        if [ "$is_dimmed" != "1" ]; then
            send_brightness "$DIM_PCT"
            is_dimmed=1
        fi
    else
        if [ "$is_dimmed" != "0" ]; then
            send_brightness "$BRIGHT_PCT"
            is_dimmed=0
        fi
    fi

    sleep "$POLL_INTERVAL"
done
