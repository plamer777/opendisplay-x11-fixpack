#!/bin/bash
# Install the receiver side (the laptop that acts as a monitor).
# Run: bash install-receiver.sh    (asks sudo for firewall rules)
set -euo pipefail
cd "$(dirname "$0")"

echo "== OpenDisplay receiver setup =="

# 1. flatpak receiver app
if ! flatpak list 2>/dev/null | grep -q app.opendisplay.Receiver; then
    echo "OpenDisplay receiver flatpak not installed."
    echo "Install od-receiver-x86_64.flatpak from"
    echo "  https://github.com/peetzweg/opendisplay/releases"
    echo "  flatpak install --user od-receiver-x86_64.flatpak"
    exit 1
fi
echo "[ok] receiver flatpak installed"

# 2. scripts
cp receiver/od_input_filter_proxy.py "$HOME/"
cp receiver/od-receiver-noinput.sh receiver/od-receiver-toggle.sh "$HOME/"
chmod +x "$HOME/od-receiver-noinput.sh" "$HOME/od-receiver-toggle.sh"
echo "[ok] scripts in $HOME"

# 3. firewall: control channel + cursor side channel
if command -v ufw >/dev/null 2>&1 && sudo -n true 2>/dev/null; then
    sudo ufw allow 9000/tcp comment 'opendisplay control+video' || true
    sudo ufw allow 9001/udp comment 'opendisplay cursor' || true
    echo "[ok] ufw rules for 9000/tcp and 9001/udp"
else
    echo "[warn] could not add ufw rules automatically."
    echo "       run manually:  sudo ufw allow 9000/tcp && sudo ufw allow 9001/udp"
fi

# 4. desktop icon
sed "s|/home/plamer|$HOME|g" receiver/Second-Display-Receiver.desktop > "$HOME/Desktop/Second-Display-Receiver.desktop"
chmod +x "$HOME/Desktop/Second-Display-Receiver.desktop"
echo "[ok] desktop icon"

# 5. autostart on login (recommended: the monitor laptop just works)
mkdir -p "$HOME/.config/autostart"
sed "s|/home/plamer|$HOME|g" receiver/od-receiver-autostart.desktop > "$HOME/.config/autostart/od-receiver-autostart.desktop"
echo "[ok] autostart on login enabled (delete ~/.config/autostart/od-receiver-autostart.desktop to disable)"

echo
echo "Done. The receiver starts automatically on login."
echo "Manual control: the 'Second Display Receiver' desktop icon toggles it."
