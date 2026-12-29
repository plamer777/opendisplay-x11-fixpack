#!/bin/bash
# OpenDisplay: extend this desktop onto the receiver laptop.
# Usage: od-extend.sh [host:port]   (default 192.168.1.10:9000)
# Foreground process: Ctrl+C disconnects. For one-click desktop use see
# od-toggle.sh.
#
# Architecture: the HDMI-A-0 connector is force-enabled at kernel level
# (debugfs force or GRUB video= parameter), so it is a genuinely CONNECTED
# output: Cinnamon paints the wallpaper natively, GTK sees both monitors
# and popup menus position correctly. od-sender only CAPTURES this output
# (--output): it creates nothing, so zombie virtual displays are impossible
# by design. The sweep below stays as a safety net for legacy crashed
# sessions from before this scheme.

set -u
RECEIVER="${1:-192.168.1.10:9000}"
OUTPUT="HDMI-A-0"
MODE="1920x1200_60.00"
MODELINE="193.25 1920 2056 2256 2592 1200 1203 1209 1245 -hsync +vsync"

# --- Kernel-force the HDMI connector connected (no-op when already on).
# Passwordless via the sudoers-scoped helper; without this the output is
# disconnected and od-sender would fall back to spare-connector mode.
sudo -n /usr/local/bin/od-force-hdmi 2>/dev/null

# --- Zombie sweep: force-enabled disconnected outputs left by pre-adopt
# sessions keep an active CRTC and corrupt the framebuffer layout (screen
# wider than the real outputs, dead strips, shifted wallpaper).
for out in $(xrandr 2>/dev/null | grep -oE "^[A-Za-z0-9-]+ disconnected [0-9]+x[0-9]+\+[0-9]+\+[0-9]+" | awk '{print $1}'); do
    echo "od-extend: killing zombie output $out"
    xrandr --output "$out" --off 2>/dev/null
done
od-sender clean >/dev/null 2>&1

# --- Prepare the streaming output. Kernel-forced without EDID it offers
# only 640x480; install the real mode if missing, then enable right of eDP.
if ! xrandr 2>/dev/null | sed -n "/^${OUTPUT} /,/^[A-Za-z]/p" | grep -q "$MODE"; then
    xrandr --newmode $MODE $MODELINE 2>/dev/null
    xrandr --addmode "$OUTPUT" $MODE 2>/dev/null
fi
xrandr --output "$OUTPUT" --mode $MODE --pos 1920x0 2>/dev/null

notify-send "OpenDisplay" "Extending onto $RECEIVER — Ctrl+C in terminal or the desktop icon to stop" 2>/dev/null
exec od-sender connect "$RECEIVER" --backend x11 --output "$OUTPUT"
