#!/usr/bin/env bash
# Install display-switcher into the current user's home. No root required.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN="${XDG_BIN_HOME:-$HOME/.local/bin}"
SHARE="${XDG_DATA_HOME:-$HOME/.local/share}/kde-powertools"
UNITS="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"
ACCEL="${XDG_DATA_HOME:-$HOME/.local/share}/kglobalaccel"

say() { printf '\033[1;32m==>\033[0m %s\n' "$1"; }
warn() { printf '\033[1;33m!!\033[0m %s\n' "$1"; }

# --- preflight --------------------------------------------------------------

[ "${XDG_SESSION_TYPE:-}" = "wayland" ] || warn "not a Wayland session; this targets Plasma 6 on Wayland"
command -v kscreen-doctor >/dev/null || { echo "kscreen-doctor is required"; exit 1; }
command -v qml6 >/dev/null || warn "qml6 not found; the chooser will fall back to kdialog"

# --- files ------------------------------------------------------------------

say "installing to $BIN"
mkdir -p "$BIN" "$SHARE" "$UNITS" "$ACCEL"
install -m 0755 "$HERE/bin/display-layout" "$BIN/display-layout"
install -m 0755 "$HERE/bin/display-hotplug-guard" "$BIN/display-hotplug-guard"
install -m 0644 "$HERE/qml/display-osd.qml" "$SHARE/display-osd.qml"
install -m 0644 "$HERE/systemd/kde-powertools-hotplug-guard.service" \
    "$UNITS/kde-powertools-hotplug-guard.service"

# --- shortcut ---------------------------------------------------------------
#
# Shadows /usr/share/kglobalaccel/org.kde.kscreen.desktop, reusing the same
# component and action name so the Display key binding already stored in
# kglobalshortcutsrc keeps matching; only Exec changes. The file needs the
# executable bit because this directory is not a standard applications dir and
# KIO refuses to launch untrusted desktop files without it.

say "binding the Display key (Fn+F7) and Meta+P"
cat > "$ACCEL/org.kde.kscreen.desktop" <<EOF
#!/usr/bin/env xdg-open
[Desktop Entry]
Type=Application
Name=Display Configuration
Icon=preferences-desktop-display
Actions=ShowOSD
StartupNotify=false
X-KDE-GlobalShortcutType=Service

# Installed by kde-powertools/display-switcher. Points the Display key at a
# chooser that works with more than two outputs; the stock KScreen OSD renders
# but silently does nothing there. Remove this file to restore stock behaviour.
[Desktop Action ShowOSD]
Name=Switch Display
Exec=$BIN/display-layout --menu
X-KDE-Shortcuts=Display,Meta+P
EOF
chmod 0755 "$ACCEL/org.kde.kscreen.desktop"

# --- service ----------------------------------------------------------------

if command -v systemctl >/dev/null; then
    say "enabling the hotplug guard"
    systemctl --user daemon-reload
    systemctl --user enable --now kde-powertools-hotplug-guard.service || \
        warn "could not start the guard; check: systemctl --user status kde-powertools-hotplug-guard"
fi

say "done"
cat <<EOF

  Try it:      display-layout --list
  Chooser:     display-layout --menu

  IMPORTANT: kglobalaccel resolves a shortcut's target once, at login. The
  Fn+F7 / Meta+P binding will not pick up this install until you log out and
  back in. Everything else works immediately.

  Make sure $BIN is on your PATH.
EOF
