#!/usr/bin/env bash
# Runs before KWin starts (systemd ExecStartPre, installed by install.sh).
# A native KWin plugin only works with the exact KWin it was built against, so
# rebuild whenever libkwin changes. If the rebuild fails, remove the plugin so
# KWin never loads a stale one: Super+scroll stops working, nothing else breaks.
set -u
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGINS="${XDG_DATA_HOME:-$HOME/.local/share}/../lib/qt6/plugins"
PLUGINS="$(realpath -m "$PLUGINS")"
SO="$PLUGINS/kwin/effects/plugins/superscroll.so"
PREFIX="$(realpath -m "$PLUGINS/../../..")"

lib="$(ldconfig -p 2>/dev/null | awk '/libkwin\.so\.6 /{print $NF; exit}')"
[ -n "$lib" ] || lib="$(ls /usr/lib*/libkwin.so.6 /usr/lib/*/libkwin.so.6 2>/dev/null | head -1)"
want="$(stat -Lc '%n %s %Y' "$lib" 2>/dev/null)"

[ -f "$SO" ] && [ "$(cat "$HERE/.built-for" 2>/dev/null)" = "$want" ] && exit 0
echo "super-scroll: building for $want"
if cmake -S "$HERE/src" -B "$HERE/build" -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX="$PREFIX" \
        -DKDE_INSTALL_PLUGINDIR=lib/qt6/plugins >"$HERE/build.log" 2>&1 \
   && cmake --build "$HERE/build" -j >>"$HERE/build.log" 2>&1 \
   && cmake --install "$HERE/build" >>"$HERE/build.log" 2>&1; then
    echo "$want" > "$HERE/.built-for"
else
    echo "super-scroll: build FAILED, plugin removed (see $HERE/build.log)"
    rm -f "$SO" "$HERE/.built-for"
    exit 1
fi
