#!/usr/bin/env bash
# Install the GNOME-style overview effect into the current user's home. No root required.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

say() { printf '\033[1;32m==>\033[0m %s\n' "$1"; }
warn() { printf '\033[1;33m!!\033[0m %s\n' "$1"; }

[ "${XDG_SESSION_TYPE:-}" = "wayland" ] || warn "not a Wayland session; this targets Plasma 6 on Wayland"
for c in kpackagetool6 kwriteconfig6; do command -v $c >/dev/null || { echo "$c is required"; exit 1; }; done

say "installing the gnomeoverview KWin effect"
kpackagetool6 --type KWin/Effect --upgrade "$HERE/effect/gnomeoverview" >/dev/null 2>&1 \
    || kpackagetool6 --type KWin/Effect --install "$HERE/effect/gnomeoverview"
kwriteconfig6 --file kwinrc --group Plugins --key gnomeoverviewEnabled true

# By default a bare Meta press opens the application launcher (a KWin
# "modifier-only shortcut"). Hand Meta to the overview instead: the effect
# registers bare Meta as its own shortcut on first load.
say "freeing the Super key from the application launcher"
kwriteconfig6 --file kwinrc --group ModifierOnlyShortcuts --key Meta ""

if grep -q 'org.kde.plasma.kickerdash' "${XDG_CONFIG_HOME:-$HOME/.config}/plasma-org.kde.plasma.desktop-appletsrc" 2>/dev/null; then
    warn "an Application Dashboard widget is in your panel; if it uses Meta+A, Super+A won't reach the app grid (see README)"
fi

command -v qdbus6 >/dev/null && qdbus6 org.kde.KWin /KWin reconfigure >/dev/null 2>&1 || true

say "done"
cat <<'MSG'

  IMPORTANT: KWin only discovers new effects at startup, and caches effect QML
  for the whole session. Log out and back in once, then press Super.

  If Super still opens the launcher (an older binding wins), set it in
  System Settings > Shortcuts > KWin > "Toggle GNOME-style Overview".
MSG
