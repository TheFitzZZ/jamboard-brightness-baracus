# jamboard-brightness

Hardware backlight control for the Google Jamboard running LineageOS.

The Jamboard's display backlight is controlled by an MStar scaler chip connected via UART — not through standard Android brightness APIs. LineageOS has no driver for this. This repo provides a shell-based solution reverse-engineered from the stock `scalerdaemon` binary.

## What's in here

- **`auto-dim.sh`** — Daemon that dims the display after idle and restores brightness on touch activity
- **`set-brightness.sh`** — One-shot brightness control from your host via ADB

## Hardware

The Jamboard has three boards:

```
Tegra TX1 (Android) ---UART 9600---> MStar Scaler → Backlight
                    \
                     ---USB ACM----> HazelRed (Touch only)
```

The scaler is on `/dev/ttyTHS1` at 9600 baud. HazelRed handles touch processing and is not involved in brightness control.

## UART Protocol

Set-brightness command (10 bytes):

```
6E 51 86 03 F5 DD 85 FE <pct> <pct XOR E9>

pct = 0x00–0x64 (0–100%)
```

Examples:

| Brightness | Bytes |
|---|---|
| 0% | `6E 51 86 03 F5 DD 85 FE 00 E9` |
| 50% | `6E 51 86 03 F5 DD 85 FE 32 DB` |
| 100% | `6E 51 86 03 F5 DD 85 FE 64 8D` |

0% is not fully off — the scaler enforces a minimum backlight level.

## Setup

### Auto-Dim Daemon

```bash
# Connect to Jamboard
adb connect <jamboard-ip>:5555
adb root

# Push and start
adb push auto-dim.sh /data/local/tmp/auto-dim.sh
adb shell chmod 755 /data/local/tmp/auto-dim.sh
adb shell nohup /data/local/tmp/auto-dim.sh > /dev/null 2>&1 &
```

Default: 90% active, 1% after 60s idle. Configure via environment variables:

```bash
adb shell "BRIGHT_PCT=70 DIM_PCT=5 IDLE_TIMEOUT=120 nohup /data/local/tmp/auto-dim.sh &"
```

### Manual Brightness

```bash
# From host (requires ADB connection)
./set-brightness.sh 50

# Or directly on device
stty -F /dev/ttyTHS1 9600 raw -echo
printf '\x6E\x51\x86\x03\xF5\xDD\x85\xFE\x32\xDB' > /dev/ttyTHS1
```

### Persistence

The daemon doesn't survive reboots on its own. Options:

1. **Cron on a host machine** — check every few minutes, restart via ADB if not running
2. **Android init.rc** — may work on Android ≤13; Android 15 ignores late-added .rc files
3. **Startup script** — add to an existing boot script if your ROM supports it

## How it works

1. Polls `dumpsys power` → `mLastUserActivityTime` every 3 seconds
2. Compares against `/proc/uptime` to calculate idle duration
3. Sends UART brightness command when state changes (active ↔ idle)
4. Only writes to UART on transitions, not every poll cycle

## Dead ends (for future explorers)

- `/sys/class/leds/mrt:white:front/brightness` — this is the **white status LED** on the case, not the backlight
- `/sys/class/backlight` — doesn't exist on this hardware
- DDC/CI — panel doesn't respond
- GPIO `lcd-bl-en` / `vdd-disp-3v0` — claimed by kernel regulators, non-functional
- Stock `scalerdaemon` — crashes on Android 15 (libbinder ABI mismatch)

## Other scaler commands

The stock binary has ~66 commands including input source switching, speaker control, and firmware version queries. Only `set-brightness` has been decoded so far. PRs welcome if you figure out more.

## Credits

Reverse-engineered from the stock Jamboard `scalerdaemon` binary via `objdump` disassembly (aarch64). Set-brightness function at offset `0x55a4`, UART write at `0x7610`.

## License

MIT
