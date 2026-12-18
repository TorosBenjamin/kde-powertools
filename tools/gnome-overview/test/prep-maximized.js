// Test setup: maximize all normal windows, then raise the OLDEST one (Konsole),
// so stacking order differs from creation order.
for (const w of workspace.windowList()) {
    if (w.normalWindow) w.setMaximize(true, true);
}
const k = workspace.windowList().find(w => w.caption.includes("Konsole"));
if (k) workspace.activeWindow = k;
