#!/usr/bin/env bash
# Build and install super-scroll into the current user's home. No root required.
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SHARE="${XDG_DATA_HOME:-$HOME/.local/share}/kde-powertools/super-scroll"
PLUGINS="$(realpath -m "${XDG_DATA_HOME:-$HOME/.local/share}/../lib/qt6/plugins")"
DROPIN="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user/plasma-kwin_wayland.service.d"

say() { printf '\033[1;32m==>\033[0m %s\n' "$1"; }

for c in cmake c++ systemctl; do command -v $c >/dev/null || { echo "$c is required"; exit 1; }; done
[ -f /usr/share/ECM/cmake/ECMConfig.cmake ] || [ -d /usr/share/ECM ] \
    || { echo "extra-cmake-modules is required"; exit 1; }
ls /usr/include/kwin/effect/effect.h >/dev/null 2>&1 \
    || { echo "KWin development headers are required (/usr/include/kwin)"; exit 1; }

say "building the plugin (copied to $SHARE)"
mkdir -p "$SHARE"
rm -rf "$SHARE/src"; cp -r "$HERE/src" "$SHARE/src"
install -m 0755 "$HERE/ensure-built.sh" "$SHARE/ensure-built.sh"
rm -f "$SHARE/.built-for"
"$SHARE/ensure-built.sh"

# KWin runs as the systemd user unit plasma-kwin_wayland.service. A drop-in
# lets only KWin see the user plugin directory, and rebuilds the plugin before
# KWin starts whenever KWin was updated.
say "hooking into KWin's startup"
mkdir -p "$DROPIN"
cat > "$DROPIN/kde-powertools-super-scroll.conf" <<CONF
# Installed by kde-powertools/super-scroll. Delete this file to disable.
[Service]
Environment=QT_PLUGIN_PATH=$PLUGINS
ExecStartPre=-$SHARE/ensure-built.sh
CONF
systemctl --user daemon-reload

say "done"
cat <<'MSG'

  Log out and back in once (KWin loads native plugins at startup).
  Then: Super+scroll switches workspace, Super+Shift+scroll takes the active
  window along.
MSG
