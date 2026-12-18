// Test setup: Konsole on desktop 1, Dolphin on desktop 2, show desktop 1.
if (workspace.desktops.length < 3) workspace.createDesktop(workspace.desktops.length, "");
const d = workspace.windowList().find(w => w.caption.includes("Dolphin"));
if (d) d.desktops = [workspace.desktops[1]];
workspace.currentDesktop = workspace.desktops[0];
