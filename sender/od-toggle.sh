#!/bin/bash
# One-click toggle for the desktop icon: connect if idle, disconnect if streaming.
if pgrep -f "od-sender (connect|run)" >/dev/null 2>&1; then
    od-sender disconnect >/dev/null 2>&1
    sleep 2
    # Streaming output back to sleep: the connector stays kernel-forced
    # "connected", but a disabled output keeps windows and cursor at home.
    xrandr --output HDMI-A-0 --off 2>/dev/null
    notify-send "OpenDisplay" "Disconnected" 2>/dev/null
else
    notify-send "OpenDisplay" "Connecting…" 2>/dev/null
    setsid nohup "$HOME/bin/od-extend.sh" > "$HOME/.local/state/od-extend.log" 2>&1 &
fi
