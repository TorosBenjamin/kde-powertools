#!/usr/bin/env bash
# Install GNOME-style dynamic workspaces into the current user's home. No root required.
#
#   ./install.sh               the KWin script only
#   ./install.sh --gnome-keys  also bind Super+1..9 / Super+Shift+1..9 (see README)
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

say() { printf '\033[1;32m==>\033[0m %s\n' "$1"; }
warn() { printf '\033[1;33m!!\033[0m %s\n' "$1"; }

for c in kpackagetool6 kwriteconfig6 gdbus; do command -v $c >/dev/null || { echo "$c is required"; exit 1; }; done

say "installing the dynamicworkspaces KWin script"
kpackagetool6 --type KWin/Script --upgrade "$HERE/script/dynamicworkspaces" >/dev/null 2>&1 \
    || kpackagetool6 --type KWin/Script --install "$HERE/script/dynamicworkspaces"
kwriteconfig6 --file kwinrc --group Plugins --key dynamicworkspacesEnabled true
# One row: workspaces are a horizontal strip, like GNOME.
kwriteconfig6 --file kwinrc --group Desktops --key Rows 1
gdbus call --session --dest org.kde.KWin --object-path /KWin --method org.kde.KWin.reconfigure >/dev/null

if [ "${1:-}" = "--gnome-keys" ]; then
    say "binding Super+1..9 (switch) and Super+Shift+1..9 (move window)"
    set_keys() {  # component action component-friendly action-friendly keys
        gdbus call --session --dest org.kde.kglobalaccel --object-path /kglobalaccel \
            --method org.kde.KGlobalAccel.setForeignShortcutKeys "['$1','$2','$3','$4']" "$5" >/dev/null
    }
    META=$((0x10000000)); SHIFT=$((0x02000000))
    # Shift+1..9 as typed on a US layout, so the binding also matches there.
    SHIFTED=(0x21 0x40 0x23 0x24 0x25 0x5e 0x26 0x2a 0x28)
    for n in 1 2 3 4 5 6 7 8 9; do
        digit=$((0x30 + n))
        # Super+N belongs to the task manager by default; free it.
        set_keys plasmashell "activate task manager entry $n" plasmashell "Activate Task Manager Entry $n" "@a(ai) []"
        set_keys kwin "Switch to Desktop $n" KWin "Switch to Desktop $n" "[([$((META + digit)),0,0,0],)]"
        set_keys kwin "Window to Desktop $n" KWin "Window to Desktop $n" \
            "[([$((META + SHIFT + digit)),0,0,0],), ([$((META + ${SHIFTED[n-1]})),0,0,0],)]"
    done
fi

say "done"
cat <<'MSG'

  Active now: open a window on the last (empty) workspace and a new empty one
  appears after it; leave an empty workspace and it is removed.
MSG
