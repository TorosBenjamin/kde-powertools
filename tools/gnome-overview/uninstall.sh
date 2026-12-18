#!/usr/bin/env bash
# Remove the GNOME-style overview and give Super back to the application launcher.
set -euo pipefail

kpackagetool6 --type KWin/Effect --remove gnomeoverview 2>/dev/null || true
kwriteconfig6 --file kwinrc --group Plugins --key gnomeoverviewEnabled --delete
kwriteconfig6 --file kwinrc --group Effect-gnomeoverview --key DebugLog --delete
kwriteconfig6 --file kwinrc --group ModifierOnlyShortcuts --key Meta --delete
command -v qdbus6 >/dev/null && qdbus6 org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true

echo "Removed. Super opens the application launcher again after your next login."
