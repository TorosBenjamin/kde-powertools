#!/usr/bin/env bash
# Remove super-scroll.
set -euo pipefail

SHARE="${XDG_DATA_HOME:-$HOME/.local/share}/kde-powertools/super-scroll"
PLUGINS="$(realpath -m "${XDG_DATA_HOME:-$HOME/.local/share}/../lib/qt6/plugins")"
DROPIN="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/plasma-kwin_wayland.service.d"

rm -f "$DROPIN/kde-powertools-super-scroll.conf"
rmdir "$DROPIN" 2>/dev/null || true
rm -f "$PLUGINS/kwin/effects/plugins/superscroll.so"
rm -rf "$SHARE"
rmdir "$(dirname "$SHARE")" 2>/dev/null || true
systemctl --user daemon-reload

echo "Removed. Super+scroll stops working after your next login."
