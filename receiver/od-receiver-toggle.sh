#!/bin/bash
# One-click toggle for the receiver desktop icon.
if pgrep -f "od-receiver --listen" >/dev/null 2>&1; then
    pkill -f "od-receiver --[l]isten" 2>/dev/null
    pkill -f "od_input_[f]ilter" 2>/dev/null
    notify-send "OpenDisplay" "Receiver stopped" 2>/dev/null
else
    setsid nohup "$HOME/od-receiver-noinput.sh" > "$HOME/od-receiver.log" 2>&1 &
fi
