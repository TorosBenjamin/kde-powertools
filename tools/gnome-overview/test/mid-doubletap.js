// Toggle the overview twice in the same event-loop turn (deterministic double-tap).
for (let i = 0; i < 2; i++) {
    callDBus("org.kde.kglobalaccel", "/component/kwin", "org.kde.kglobalaccel.Component",
             "invokeShortcut", "GnomeOverview");
}
