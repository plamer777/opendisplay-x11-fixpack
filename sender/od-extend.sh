#!/bin/bash
# OpenDisplay: extend this desktop onto the receiver laptop.
# Usage: od-extend.sh [host:port]   (default 192.168.1.10:9000)
# Foreground process: Ctrl+C disconnects. For one-click desktop use see
# od-toggle.sh.

set -u
RECEIVER="${1:-192.168.1.10:9000}"

# Drop zombie virtual displays from crashed sessions: they corrupt the X
# framebuffer layout and produce garbage capture (colored stripes).
od-sender clean >/dev/null 2>&1

# Wallpaper filler: Cinnamon's nemo-desktop does not paint the root
# background onto the force-enabled output od-sender uses, so the area
# shows uninitialized GPU memory. This paints the real wallpaper there as
# a borderless below-all window (windows render correctly in that region).
pkill -f "od-wallpaper-[f]ill" 2>/dev/null
(
    for _ in $(seq 1 30); do
        sleep 1
        if xrandr 2>/dev/null | grep -q "^[^ ]*disconnected [0-9]"; then
            DISPLAY=:0 python3 "$HOME/bin/od-wallpaper-fill.py" >/dev/null 2>&1 &
            break
        fi
    done
) &

notify-send "OpenDisplay" "Extending onto $RECEIVER — Ctrl+C in terminal or the desktop icon to stop" 2>/dev/null
exec od-sender connect "$RECEIVER"
