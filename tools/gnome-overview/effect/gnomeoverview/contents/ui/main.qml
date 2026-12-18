// GNOME-style Overview for KWin 6 (declarative effect).
// Window layout comes from KWin's own WindowHeap (org.kde.kwin.private.effects),
// which expects the root object to be called `effect` and to expose the
// properties/functions/signals marked "WindowHeap contract" below.

import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.kwin as KWinComponents

KWinComponents.SceneEffect {
    id: effect

    property bool activated: false
    // What the overview shows: "workspaces" (Super) or "apps" (Super+A).
    // Typing shows search on top of either; clearing it returns to this mode.
    property string mode: "workspaces"
    readonly property int animationDuration: Math.round(Kirigami.Units.longDuration * 1.5)

    // --- WindowHeap contract -------------------------------------------------
    // 0 = windows at their real positions, 1 = organized into the grid.
    property real partialActivationFactor: 0
    property bool gestureInProgress: false

    // Number of ScreenViews that exist. KWin silently refuses to start a scene
    // effect while another full-screen effect runs (e.g. the slide after
    // Super+1), leaving us "visible" with no views: see ensureStarted().
    property int liveViews: 0

    // Test harness: kwinrc [Effect-gnomeoverview] DebugLog=true
    readonly property bool debugLog: configuration.DebugLog === true
    // checkItemDragged/DroppedOutOfScreen() and the itemDragged/DroppedOutOfScreen
    // signals are provided by SceneEffect itself.
    // --------------------------------------------------------------------------

    Behavior on partialActivationFactor {
        NumberAnimation {
            duration: effect.animationDuration
            easing.type: Easing.OutCubic
        }
    }

    // Note: KWin's QML engine caches these files per session, so edits only show
    // up after a re-login. Test them in a nested KWin instead: ../../test/govtest.sh
    delegate: Component {
        ScreenView {}
    }

    KWinComponents.ShortcutHandler {
        name: "GnomeOverview"
        sequence: "Meta"
        text: "Toggle GNOME-style Overview"
        onActivated: effect.toggle()
    }

    KWinComponents.ShortcutHandler {
        name: "GnomeOverviewApps"
        text: "Toggle GNOME-style App Grid"
        sequence: "Meta+A"
        onActivated: effect.toggleApps()
    }

    // Hide once the close animation has actually reached 0, so its last frame
    // (windows exactly at their real positions) is always shown. The timer is
    // only a safety net in case the animation is skipped.
    onPartialActivationFactorChanged: {
        if (!activated && partialActivationFactor === 0) {
            deactivateTimer.stop();
            // Deferred a tick so per-window handlers (e.g. debug logging of the
            // final frame) run before the views are torn down.
            Qt.callLater(() => { if (!effect.activated) effect.visible = false; });
        }
    }
    Timer {
        id: deactivateTimer
        interval: effect.animationDuration * 2
        onTriggered: effect.visible = false
    }

    function toggle() {
        if (activated) {
            deactivate();
        } else {
            mode = "workspaces";
            activate();
        }
        govState();
    }

    function toggleApps() {
        if (!activated) {
            mode = "apps";
            activate();
        } else if (mode === "apps") {
            deactivate();
        } else {
            mode = "apps";
        }
        govState();
    }

    function govState() {
        if (debugLog) {
            console.log("GOV " + JSON.stringify({ k: "ev", ev: "state", t: Date.now(),
                open: activated, mode: mode }));
        }
    }

    function govEvent(name) {
        if (debugLog) {
            console.log("GOV " + JSON.stringify({ k: "ev", ev: name, t: Date.now(),
                f: partialActivationFactor, open: activated, visible: visible }));
        }
    }

    function activate() {
        govEvent("activate");
        if (activated) {
            return;
        }
        deactivateTimer.stop();
        visible = true;
        activated = true;
        // Let the delegates get created at factor 0 first, then animate out.
        startRetry.attempts = 0;
        Qt.callLater(ensureStarted);
    }

    // Animate open once KWin has really created our views; if it refused
    // (another full-screen effect was running), retry until it's free.
    // The activated check guards a quick second toggle (double-tapping Super).
    function ensureStarted() {
        govEvent("ensure-started views=" + liveViews);
        if (!activated) {
            return;
        }
        if (liveViews > 0) {
            partialActivationFactor = 1;
            return;
        }
        if (++startRetry.attempts > 200) { // ~10 s: give up rather than get stuck
            activated = false;
            visible = false;
            return;
        }
        govEvent("retry-start");
        visible = false;
        visible = true;
        startRetry.restart();
    }
    Timer {
        id: startRetry
        property int attempts: 0
        interval: 50
        onTriggered: effect.ensureStarted()
    }

    function deactivate() {
        govEvent("deactivate");
        if (!activated) {
            return;
        }
        activated = false;
        startRetry.stop();
        if (partialActivationFactor === 0) {
            // Closed before the open animation even started (quick double toggle):
            // the factor won't *change*, so the hide-on-zero handler won't fire.
            visible = false;
            return;
        }
        partialActivationFactor = 0;
        deactivateTimer.restart();
    }
}
