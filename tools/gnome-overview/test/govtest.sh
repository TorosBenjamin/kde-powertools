#!/bin/bash
# Automated tests for the gnomeoverview effect, run in a throwaway nested KWin.
#
# usage: govtest.sh [scenario...]      (default: all)
#   scenarios: stack   - two maximized windows, oldest raised; open + close
#              switch  - windows on desktops 1 and 2; open, switch, close
#              doubletap - open and close back to back (regression: stuck open)
#              afterswitch - Super pressed right after a Super+N workspace switch
#              nostrip - workspace thumbnails turned off (ShowWorkspaceStrip=false)
#              modes - Super / Super+A transitions
#              apps - Super+A app grid
#              search - overview opened with the query 'konsole' typed
# env: SLOW=n  animation slow-down factor (default 3, more samples per animation)
#      SHOTS=1 also save a screenshot when the overview is open (for looks only)
#
# The nested KWin gets its own XDG_CONFIG_HOME (copies of the real kwinrc etc.)
# with [Effect-gnomeoverview] DebugLog=true, so the real session is never touched.
# The effect then logs per-frame geometry ("GOV {json}") and check.py asserts on it.
set -u
HERE="$(cd "$(dirname "$0")" && pwd)"
EFFECT="$HERE/../effect/gnomeoverview"
SLOW=${SLOW:-3}
SCENARIOS=("$@"); [ ${#SCENARIOS[@]} -eq 0 ] && SCENARIOS=(stack switch doubletap afterswitch nostrip modes apps search)
OUTROOT=${GOVTEST_OUT:-${TMPDIR:-/tmp}/govtest}

kpackagetool6 --type KWin/Effect --upgrade "$EFFECT" >/dev/null 2>&1 \
  || kpackagetool6 --type KWin/Effect --install "$EFFECT" >/dev/null

overall=0
for sc in "${SCENARIOS[@]}"; do
  OUT="$OUTROOT/$sc"; rm -rf "$OUT"; mkdir -p "$OUT/config"
  for f in kwinrc kdeglobals kglobalshortcutsrc kwinrulesrc; do
    [ -f "$HOME/.config/$f" ] && cp "$HOME/.config/$f" "$OUT/config/"
  done
  kwriteconfig6 --file "$OUT/config/kwinrc" --group Effect-gnomeoverview --key DebugLog true
  # Every scenario starts from the defaults, except nostrip.
  kwriteconfig6 --file "$OUT/config/kwinrc" --group Effect-gnomeoverview --key ShowWorkspaceStrip \
    "$([ "$sc" = nostrip ] && echo false || echo true)"
  kwriteconfig6 --file "$OUT/config/kwinrc" --group Effect-gnomeoverview --key DebugQuery \
    "$([ "$sc" = search ] && echo konsole || echo '')"
  kwriteconfig6 --file "$OUT/config/kdeglobals" --group KDE --key AnimationDurationFactor "$SLOW"

  case $sc in
    stack)  PREP="$HERE/prep-maximized.js";  MID="" ;;
    switch) PREP="$HERE/prep-neighbours.js"; MID="$HERE/mid-switch-next.js" ;;
    doubletap) PREP="$HERE/prep-maximized.js"; MID="$HERE/mid-doubletap.js" ;;
    afterswitch) PREP="$HERE/prep-neighbours.js"; MID="" ;;
    nostrip) PREP="$HERE/prep-neighbours.js"; MID="" ;;
    modes) PREP="$HERE/prep-maximized.js"; MID="" ;;
    apps) PREP="$HERE/prep-maximized.js"; MID="" ;;
    search) PREP="$HERE/prep-maximized.js"; MID="" ;;
    *) echo "unknown scenario $sc"; overall=1; continue ;;
  esac

  export OUT PREP MID SC="$sc" SHOTS="${SHOTS:-0}"
  timeout 90 env XDG_CONFIG_HOME="$OUT/config" dbus-run-session -- bash -c '
    unset QT_QPA_PLATFORM
    mark() { echo "$(date +%s%3N) $1" >> "$OUT/marks"; }
    runjs() {  # load + start a KWin script in the nested session
      timeout 5 gdbus call --session --dest org.kde.KWin --object-path /Scripting \
        --method org.kde.kwin.Scripting.loadScript "$1" "$2" >/dev/null
      timeout 5 gdbus call --session --dest org.kde.KWin --object-path /Scripting \
        --method org.kde.kwin.Scripting.start >/dev/null
    }
    inv() { timeout 5 gdbus call --session --dest org.kde.kglobalaccel --object-path /component/kwin \
              --method org.kde.kglobalaccel.Component.invokeShortcut "${1:-GnomeOverview}" >/dev/null; }

    QT_FORCE_STDERR_LOGGING=1 kwin_wayland --width 1280 --height 720 --socket wl-nest >"$OUT/kwin.log" 2>&1 &
    KW=$!
    for i in $(seq 40); do [ -S "$XDG_RUNTIME_DIR/wl-nest" ] && break; sleep 0.25; done
    [ -S "$XDG_RUNTIME_DIR/wl-nest" ] || { echo "nested kwin failed to start"; kill $KW; exit 1; }
    sleep 2
    export WAYLAND_DISPLAY=wl-nest QT_QPA_PLATFORM=wayland
    timeout 80 konsole --separate >/dev/null 2>&1 </dev/null & A1=$!
    sleep 1.5
    timeout 80 dolphin --new-window >/dev/null 2>&1 </dev/null & A2=$!
    sleep 3
    runjs "$PREP" prep; sleep 1.5

    if [ "$SC" = modes ]; then
      # Super+A (open apps), Super (close), Super (open workspaces),
      # Super+A (switch to apps), Super+A (close).
      mark open
      inv GnomeOverviewApps; sleep 1.5
      inv GnomeOverview;     sleep 1.5
      inv GnomeOverview;     sleep 1.5
      inv GnomeOverviewApps; sleep 1.5
      mark close
      inv GnomeOverviewApps; sleep 3
      mark end
    elif [ "$SC" = apps ]; then
      mark open;  inv GnomeOverviewApps; sleep 3
      mark close; inv GnomeOverviewApps; sleep 3
      mark end
    elif [ "$SC" = afterswitch ]; then
      # Super+1-style switch, then press Super while the slide still runs.
      timeout 5 gdbus call --session --dest org.kde.kglobalaccel --object-path /component/kwin \
        --method org.kde.kglobalaccel.Component.invokeShortcut "Switch to Desktop 2" >/dev/null
      sleep 0.1
      mark open; inv; sleep 8; mark close; inv; sleep 3; mark end
    elif [ "$SC" = doubletap ]; then
      mark open; mark close; runjs "$MID" doubletap; sleep 4; mark end
    else
    mark open;   inv; sleep 3
    [ "$SHOTS" = 1 ] && timeout 5 spectacle -b -n -f -o "$OUT/open.png" >/dev/null 2>&1 </dev/null
    if [ -n "$MID" ]; then mark switch; runjs "$MID" mid; sleep 3; fi
    mark close;  inv; sleep 3
    mark end
    fi
    kill $A1 $A2 $KW 2>/dev/null; sleep 1; kill -9 $A1 $A2 $KW 2>/dev/null
    # Services the nested D-Bus auto-started (portals etc.) outlive it and keep
    # our stdout open; kill everything that belongs to this nested bus.
    for p in $(pgrep -u "$USER"); do
      a=$(tr "\0" "\n" < /proc/$p/environ 2>/dev/null | sed -n "s/^DBUS_SESSION_BUS_ADDRESS=//p")
      [ "$a" = "$DBUS_SESSION_BUS_ADDRESS" ] && [ $p != $$ ] && kill $p 2>/dev/null
    done
  ' >"$OUT/session.out" 2>&1
  echo "=== scenario: $sc"
  python3 -I "$HERE/check.py" "$OUT" "$sc" || overall=1
done
exit $overall
