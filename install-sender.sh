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

# 4. kernel-force helper (sudo, one time): the HDMI connector is force-enabled
# at kernel level so it is a genuinely connected output — native wallpaper,
# correct popup placement, and od-sender captures it without creating
# anything (zombie virtual displays impossible by design). The helper is
# allow-listed in sudoers so the launcher can use it without a password.
if [ ! -f /usr/local/bin/od-force-hdmi ]; then
    echo "Installing /usr/local/bin/od-force-hdmi + sudoers rule (asks your password once)"
    sudo install -m 755 sender/od-force-hdmi /usr/local/bin/od-force-hdmi
    echo "$USER ALL=(root) NOPASSWD: /usr/local/bin/od-force-hdmi" | sudo tee /etc/sudoers.d/od-force-hdmi >/dev/null
    sudo chmod 440 /etc/sudoers.d/od-force-hdmi
fi
echo "[ok] kernel-force helper"

# 5. desktop icon
sed "s|/home/plamer|$HOME|g" sender/Second-Display.desktop > "$HOME/Desktop/Second-Display.desktop"
chmod +x "$HOME/Desktop/Second-Display.desktop"
echo "[ok] desktop icon: ~/Desktop/Second-Display.desktop"
echo "    (first launch may need right-click -> Allow Launching)"

echo
echo "Done. Click 'Second Display' on the desktop to connect/disconnect."
echo "Receiver laptop must be running its receiver stack first."
