#!/bin/bash
# Install the sender side (the laptop whose desktop gets extended).
# Run: bash install-sender.sh
set -euo pipefail
cd "$(dirname "$0")"

echo "== OpenDisplay sender setup =="

# 1. od-sender binary
if ! command -v od-sender >/dev/null 2>&1; then
    echo "od-sender not found in PATH."
    echo "Download od-sender-x86_64-unknown-linux-gnu from"
    echo "  https://github.com/peetzweg/opendisplay/releases"
    echo "and install it as ~/.local/bin/od-sender (chmod +x), then re-run."
    exit 1
fi
echo "[ok] od-sender: $(command -v od-sender)"

# 2. scripts
mkdir -p "$HOME/bin" "$HOME/.local/state"
cp sender/od-extend.sh sender/od-toggle.sh sender/od-wallpaper-fill.py "$HOME/bin/"
chmod +x "$HOME/bin/od-extend.sh" "$HOME/bin/od-toggle.sh" "$HOME/bin/od-wallpaper-fill.py"
echo "[ok] scripts in ~/bin"

# 3. python GTK for the wallpaper filler
if ! python3 -c "import gi" 2>/dev/null; then
    echo "python3-gi missing — install it: sudo apt install python3-gi"
    exit 1
fi
echo "[ok] python3-gi"

# 4. desktop icon
sed "s|/home/plamer|$HOME|g" sender/Second-Display.desktop > "$HOME/Desktop/Second-Display.desktop"
chmod +x "$HOME/Desktop/Second-Display.desktop"
echo "[ok] desktop icon: ~/Desktop/Second-Display.desktop"
echo "    (first launch may need right-click -> Allow Launching)"

echo
echo "Done. Click 'Second Display' on the desktop to connect/disconnect."
echo "Receiver laptop must be running its receiver stack first."
