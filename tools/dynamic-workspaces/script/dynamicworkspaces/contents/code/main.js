// GNOME-style dynamic virtual desktops for KWin 6.
// Invariant: the last desktop is always empty, and no other desktop is empty
// unless you're currently on it (it gets removed once you leave).

let busy = false;

// At login, KWin recreates the saved desktops *before* session restore reopens
// the apps that belong on them. Don't delete "empty" desktops during that
// window, or the restored apps all fall back to desktop 1.
const startedAt = Date.now();
const RESTORE_GRACE_MS = 30000;

function relevant(w) {
    // Normal app windows that live on specific desktops (not "all desktops").
    return w.normalWindow && !w.skipTaskbar && w.desktops.length > 0;
}

function occupied(desktop, exclude) {
    return workspace.windowList().some(
        w => w !== exclude && relevant(w) && w.desktops.includes(desktop));
}

function update(exclude) {
    if (busy) return;   // removeDesktop/createDesktop fire signals back at us
    busy = true;
    try {
        let ds = workspace.desktops;
        if (occupied(ds[ds.length - 1], exclude)) {
            workspace.createDesktop(ds.length, "");
        }
        ds = workspace.desktops;
        const restoring = Date.now() - startedAt < RESTORE_GRACE_MS;
        // Walk backwards so indices stay valid; never touch the trailing empty one.
        for (let i = ds.length - 2; i >= 0; i--) {
            const d = ds[i];
            if (!restoring && d !== workspace.currentDesktop && !occupied(d, exclude)) {
                workspace.removeDesktop(d);
            }
        }
        // Keep names in sync with position (new desktops are created unnamed).
        workspace.desktops.forEach((d, i) => {
            const want = "Desktop " + (i + 1);
            if (d.name !== want) d.name = want;
        });
    } finally {
        busy = false;
    }
}

function watch(w) {
    w.desktopsChanged.connect(() => update());
}

workspace.windowList().forEach(watch);
workspace.windowAdded.connect(w => { watch(w); update(); });
workspace.windowRemoved.connect(w => update(w));   // w may still be listed
workspace.currentDesktopChanged.connect(() => update());
update();
