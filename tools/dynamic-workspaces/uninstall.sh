#!/usr/bin/env bash
# Remove dynamic workspaces. Existing workspaces are left as they are.
set -euo pipefail

gdbus call --session --dest org.kde.KWin --object-path /Scripting \
    --method org.kde.kwin.Scripting.unloadScript dynamicworkspaces >/dev/null 2>&1 || true
kpackagetool6 --type KWin/Script --remove dynamicworkspaces 2>/dev/null || true
kwriteconfig6 --file kwinrc --group Plugins --key dynamicworkspacesEnabled --delete
gdbus call --session --dest org.kde.KWin --object-path /KWin --method org.kde.KWin.reconfigure >/dev/null || true

echo "Removed. Shortcuts set with --gnome-keys are kept; reset them in"
echo "System Settings > Shortcuts > KWin / Plasma Workspace if you want the defaults back."
