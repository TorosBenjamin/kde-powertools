#!/usr/bin/env bash
# Remove display-switcher and restore stock KDE behaviour.
set -euo pipefail

BIN="${XDG_BIN_HOME:-$HOME/.local/bin}"
SHARE="${XDG_DATA_HOME:-$HOME/.local/share}/kde-powertools"
UNITS="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
ACCEL="${XDG_DATA_HOME:-$HOME/.local/share}/kglobalaccel"

if command -v systemctl >/dev/null; then
    systemctl --user disable --now kde-powertools-hotplug-guard.service 2>/dev/null || true
fi

rm -f "$BIN/display-layout" "$BIN/display-hotplug-guard"
rm -f "$SHARE/display-osd.qml"
rm -f "$UNITS/kde-powertools-hotplug-guard.service"
rm -f "$ACCEL/org.kde.kscreen.desktop"
rmdir "$SHARE" 2>/dev/null || true
rmdir "$ACCEL" 2>/dev/null || true

command -v systemctl >/dev/null && systemctl --user daemon-reload

echo "Removed. Preferences kept at \${XDG_CONFIG_HOME:-~/.config}/kde-powertools-display.json"
echo "The Display key returns to the stock KScreen OSD after your next login."
