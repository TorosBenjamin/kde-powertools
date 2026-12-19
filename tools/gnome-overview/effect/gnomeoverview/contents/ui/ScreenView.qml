import QtQuick
import QtQuick.Effects
import org.kde.kirigami as Kirigami
import org.kde.kwin as KWinComponents
import org.kde.kwin.private.effects

FocusScope {
    id: container
    focus: true

    Component.onCompleted: effect.liveViews++
    Component.onDestruction: effect.liveViews--

    // WindowHeap looks these names up from its creation context.
    readonly property QtObject targetScreen: KWinComponents.SceneView.screen
    // The ONLY animation driver: 0 = closed (windows at real positions), 1 = open.
    readonly property real f: effect.partialActivationFactor

    // Workspace thumbnails at the top: optional (Desktop Effects > configure).
    readonly property bool showStrip: effect.configuration.ShowWorkspaceStrip !== false
    readonly property real stripHeight: Math.round(height * 0.11)
    readonly property bool searching: searchField.text.length > 0
    // Workspaces are hidden while the app grid or search is up, but always
    // shown while closing, so windows still animate back to their places.
    readonly property bool workspacesHidden: effect.activated && (searching || effect.mode !== "workspaces")

    // Fresh state every time the overview opens.
    Connections {
        target: effect
        function onActivatedChanged() {
            if (effect.activated) {
                searchField.text = "";
                if (effect.debugLog && effect.configuration.DebugQuery) {
                    searchField.text = effect.configuration.DebugQuery;
                }
                container.forceActiveFocus();
            }
        }
    }

    function switchDesktop(step) {
        const ds = KWinComponents.Workspace.desktops;
        const j = ds.indexOf(KWinComponents.Workspace.currentDesktop) + step;
        if (j >= 0 && j < ds.length) {
            KWinComponents.Workspace.currentDesktop = ds[j];
        }
    }

    Keys.onPressed: event => {
        if (event.key === Qt.Key_Escape) {
            effect.deactivate();
        } else if (effect.mode === "apps" && container.appGrid && container.appGrid.navigate(event.key)) {
            // arrows move through the app grid
        } else if (effect.mode !== "apps" && (event.key === Qt.Key_Left || event.key === Qt.Key_Right)) {
            switchDesktop(event.key === Qt.Key_Left ? -1 : 1);
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            if (effect.mode === "apps") {
                if (container.appGrid) container.appGrid.launchCurrent();
            } else {
                effect.deactivate();
            }
        } else if (event.text.length > 0 && event.text.trim().length > 0
                   && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier | Qt.MetaModifier))) {
            // GNOME behaviour: just start typing to search.
            searchField.forceActiveFocus();
            searchField.text += event.text;
        } else {
            return;
        }
        event.accepted = true;
    }

    // ---- Background: the wallpaper, blurred. No dimming. ---------------------
    KWinComponents.DesktopBackground {
        id: wallpaper
        anchors.fill: parent
        activity: KWinComponents.Workspace.currentActivity
        desktop: KWinComponents.Workspace.currentDesktop
        outputName: container.targetScreen.name
        visible: false
        layer.enabled: true
    }

    MultiEffect {
        anchors.fill: parent
        source: wallpaper
        autoPaddingEnabled: false
        blurEnabled: true
        blurMax: 64
        blur: container.f
    }

    // Mouse wheel switches workspace (one step per notch), like GNOME.
    WheelHandler {
        property real acc: 0
        enabled: !container.workspacesHidden
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => {
            acc += event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x;
            if (Math.abs(acc) >= 120) {
                container.switchDesktop(acc < 0 ? 1 : -1);
                acc = 0;
            }
        }
    }

    // Click on empty space closes the overview, like GNOME.
    TapHandler {
        onTapped: effect.deactivate()
    }

    // ---- Workspace strip (top) -----------------------------------------------
    Row {
        id: strip
        anchors.horizontalCenter: parent.horizontalCenter
        // Fixed position (the window grid is laid out relative to it); the
        // slide-in is a visual-only transform so nothing re-lays out per frame.
        y: Kirigami.Units.gridUnit * 1.5
        transform: Translate { y: -(1 - container.f) * (strip.height + Kirigami.Units.gridUnit * 2) }
        spacing: Kirigami.Units.gridUnit
        opacity: container.workspacesHidden ? 0 : container.f
        Behavior on opacity { NumberAnimation { duration: Kirigami.Units.shortDuration } }
        visible: container.showStrip

        Repeater {
            model: KWinComponents.VirtualDesktopModel {}
            delegate: DesktopThumb {
                height: container.stripHeight
                width: Math.round(height * container.width / container.height)
                screenWidth: container.width
                screenHeight: container.height
            }
        }
    }

    // ---- Search field ----------------------------------------------------------
    Kirigami.SearchField {
        id: searchField
        anchors.horizontalCenter: parent.horizontalCenter
        // Without the strip, take its place at the top of the screen.
        y: container.showStrip ? strip.y + strip.height + Kirigami.Units.gridUnit * 1.25
                               : Kirigami.Units.gridUnit * 1.5
        width: Math.min(Kirigami.Units.gridUnit * 24, parent.width / 3)
        transform: Translate { y: -(1 - container.f) * (searchField.y + searchField.height + Kirigami.Units.gridUnit) }
        opacity: container.f
        placeholderText: "Type to search"

        // Same look as the result list: translucent and rounded, no frame.
        topPadding: Kirigami.Units.largeSpacing
        bottomPadding: Kirigami.Units.largeSpacing
        background: Rectangle {
            radius: Kirigami.Units.cornerRadius * 3
            color: Qt.alpha(Kirigami.Theme.backgroundColor, searchField.activeFocus ? 0.85 : 0.6)
            border.width: searchField.activeFocus ? 2 : 0
            border.color: Kirigami.Theme.highlightColor
            Behavior on color { ColorAnimation { duration: Kirigami.Units.shortDuration } }
        }
        focusSequence: ""

        Keys.priority: Keys.BeforeItem
        Keys.onPressed: event => {
            if (event.key === Qt.Key_Escape) {
                if (text.length > 0) {
                    text = "";
                    container.forceActiveFocus();
                } else {
                    effect.deactivate();
                }
                event.accepted = true;
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                if (container.searching) {
                    if (container.searchView) container.searchView.runCurrent();
                }
                event.accepted = true;
            } else if (container.searching && container.searchView && container.searchView.navigate(event.key)) {
                event.accepted = true;
            }
        }
    }

    // ---- App grid (Super+A) ----------------------------------------------------
    // Created only once Super+A is used, and built asynchronously: 89 icons
    // created synchronously stalled KWin for ~300 ms on every overview open.
    readonly property var appGrid: appGridLoader.item
    Loader {
        id: appGridLoader
        x: Kirigami.Units.gridUnit * 2
        y: container.contentTop
        width: parent.width - Kirigami.Units.gridUnit * 4
        height: parent.height - y - Kirigami.Units.gridUnit
        active: effect.mode === "apps"
        asynchronous: true
        // Hidden by opacity only, never `visible: false`: Row/Column positioners
        // skip layout while invisible and don't redo it when shown again, which
        // left the search sections stacked and the app row 0 x 0.
        opacity: status === Loader.Ready && effect.activated && effect.mode === "apps" && !container.searching
                 ? container.f : 0
        // Transparent items still take clicks: a click on a search result must
        // not reach the app or the Shut Down button hidden underneath it.
        enabled: effect.activated && effect.mode === "apps" && !container.searching
        Behavior on opacity { NumberAnimation { duration: Kirigami.Units.shortDuration } }
        sourceComponent: AppGrid {
            onActivated: effect.deactivate()
        }
    }

    readonly property real contentTop: searchField.y + searchField.height + Kirigami.Units.gridUnit * 1.5

    // ---- Search results (replace the windows / app grid while typing) --------
    // Created on the first keystroke, so a plain Super press stays cheap.
    readonly property var searchView: searchLoader.item
    Loader {
        id: searchLoader
        x: Kirigami.Units.gridUnit * 2
        y: container.contentTop
        width: parent.width - Kirigami.Units.gridUnit * 4
        height: parent.height - y - Kirigami.Units.gridUnit
        active: container.searching || status === Loader.Ready
        // Hidden by opacity only (see the app grid loader above).
        opacity: container.searching ? container.f : 0
        enabled: effect.activated && container.searching
        Behavior on opacity { NumberAnimation { duration: Kirigami.Units.shortDuration } }
        sourceComponent: SearchView {
            query: searchField.text
            onActivated: effect.deactivate()
        }
    }

    // ---- Workspaces: one window grid per workspace, side by side ------------
    // Like GNOME, every workspace keeps its own grid on a horizontal row of
    // "pages"; switching scrolls the row. (Swapping one grid's model made every
    // window get destroyed and re-created, which is what made them jump.)
    readonly property var desktopList: KWinComponents.Workspace.desktops
    readonly property int currentIndex: Math.max(0, desktopList.indexOf(KWinComponents.Workspace.currentDesktop))
    readonly property real peek: Math.round(width * 0.06)
    // Each workspace is a "card": a scaled-down screen with its own (sharp)
    // wallpaper. Open (f=1) it sits centred below the search field; closed (f=0)
    // it is exactly the full screen, i.e. the real desktop.
    readonly property real cardPad: Kirigami.Units.gridUnit
    readonly property real cardScale: Math.min((height - contentTop - Kirigami.Units.gridUnit * 2) / height,
                                               (width - 2 * (peek + Kirigami.Units.gridUnit * 2)) / width)
    readonly property real cardW: Math.round(width * cardScale)
    readonly property real cardH: Math.round(height * cardScale)
    readonly property real cardX: Math.round((width - cardW) / 2)
    readonly property real cardY: Math.round(contentTop + (height - contentTop - Kirigami.Units.gridUnit * 2 - cardH) / 2)
    // Distance between pages. Open: a neighbour's card starts `peek` px from the
    // screen edge. Closed: a full screen apart, so neighbours slide away.
    readonly property real stride1: Math.max(width - peek - cardX, cardW + Kirigami.Units.gridUnit * 2)
    readonly property real stride: width + (stride1 - width) * f

    // Index of the page whose window is being dragged (-1: none).
    property int dragPage: -1

    // Scroll position along the row, animated when switching workspace.
    property real scroll: currentIndex
    Behavior on scroll {
        enabled: effect.activated
        NumberAnimation { duration: effect.animationDuration; easing.type: Easing.OutCubic }
    }

    Repeater {
        model: KWinComponents.VirtualDesktopModel {}
        delegate: Item {
            id: page
            required property QtObject desktop
            required property int index
            readonly property bool current: index === container.currentIndex

            width: container.width
            height: container.height
            x: (index - container.scroll) * container.stride
            // Keep a window being dragged above the neighbouring pages.
            z: heap.dragActive ? 2 : 0
            visible: Math.abs(index - container.scroll) < 1.5 && opacity > 0
            opacity: container.workspacesHidden ? 0 : 1
            Behavior on opacity { NumberAnimation { duration: Kirigami.Units.shortDuration } }

            // The card's open-state rectangle (for input areas).
            Item {
                id: cardRect
                x: container.cardX; y: container.cardY
                width: container.cardW; height: container.cardH
            }

            // The card: full-screen sized and scaled (fixed-size layers, so
            // nothing is re-allocated per frame), interpolating from the real
            // screen (f=0) to the open card rectangle (f=1).
            Item {
                id: card
                readonly property real s: 1 + (container.cardScale - 1) * container.f
                x: container.cardX * container.f
                y: container.cardY * container.f
                width: container.width
                height: container.height
                scale: s
                transformOrigin: Item.TopLeft

                KWinComponents.DesktopBackground {
                    id: cardBg
                    anchors.fill: parent
                    activity: KWinComponents.Workspace.currentActivity
                    desktop: page.desktop
                    outputName: container.targetScreen.name
                    visible: false
                    layer.enabled: true
                }
                Rectangle {
                    id: cardMask
                    anchors.fill: parent
                    radius: Kirigami.Units.cornerRadius * 4 * container.f / card.s
                    visible: false
                    layer.enabled: true
                }
                MultiEffect {
                    anchors.fill: parent
                    source: cardBg
                    maskEnabled: true
                    maskSource: cardMask
                    maskThresholdMin: 0.5
                    maskSpreadAtMin: 1.0
                }
                // Highlight while a window is dragged over this workspace.
                Rectangle {
                    anchors.fill: parent
                    radius: cardMask.radius
                    color: Qt.alpha(Kirigami.Theme.highlightColor, 0.15)
                    border.color: Kirigami.Theme.highlightColor
                    border.width: 4 / card.s
                    visible: pageDrop.containsDrag
                }
            }

            // Margins are FIXED: animating them re-lays out the grid every frame.
            WindowHeap {
                id: heap
                anchors.fill: parent
                anchors.topMargin: container.cardY + container.cardPad
                anchors.bottomMargin: container.height - container.cardY - container.cardH + container.cardPad
                anchors.leftMargin: container.cardX + container.cardPad
                anchors.rightMargin: container.width - container.cardX - container.cardW + container.cardPad
                onDragActiveChanged: {
                    if (dragActive) {
                        container.dragPage = page.index;
                    } else if (container.dragPage === page.index) {
                        container.dragPage = -1;
                    }
                }
                // Only affects the hover outline and placement of newly opened
                // windows; the layout itself follows partialActivationFactor.
                organized: effect.activated
                absolutePositioning: true
                // The delegate smooths x/y/size with Behaviors of this duration;
                // during open/close that only adds lag, so switch it off then.
                animationDuration: (container.f > 0 && container.f < 1) ? 0 : effect.animationDuration

                delegate: WindowHeapDelegate {
                    windowHeap: heap
                    closeButtonVisible: effect.activated
                    windowTitleVisible: effect.activated
                    // Real on-screen geometry, relative to this heap (which is
                    // inset to make room for the strip, search and neighbours).
                    naturalX: window.x - window.output.geometry.x - heap.x
                    naturalY: window.y - window.output.geometry.y - heap.y
                    // The window image is a child of its grid cell, so cancel
                    // the cell's own position or the image lands offset by it.
                    offsetX: -x
                    offsetY: -y
                    // KWin puts the stacking z on the image inside the cell, which
                    // only orders it within the cell; order the cells too.
                    z: activeDragHandler.active ? 100000 : window.stackingOrder

                    // KWin draws a 6 px highlight-colour border around the hovered
                    // window. Keep its show/hide logic (hover, keyboard selection,
                    // hidden while dragging) but restyle it to match the rest of
                    // the overview: a soft translucent rounded plate behind the window.
                    property bool hoverFrameStyled: false
                    function findHoverFrame(item, depth) {
                        for (const c of item.children) {
                            if (c.border !== undefined && c.border.width === 6 && c.color.a === 0) {
                                return c;
                            }
                            const r = depth > 0 ? findHoverFrame(c, depth - 1) : null;
                            if (r) {
                                return r;
                            }
                        }
                        return null;
                    }
                    Component.onCompleted: {
                        const frame = findHoverFrame(contentItem, 3);
                        if (frame) {
                            frame.z = -1;                    // behind the window image
                            frame.border.width = 0;
                            frame.anchors.margins = -Kirigami.Units.largeSpacing * 1.5;
                            frame.radius = Kirigami.Units.cornerRadius * 3;
                            frame.color = Qt.alpha(Kirigami.Theme.textColor, 0.18);
                            hoverFrameStyled = true;
                        }
                    }

                    // ---- Test harness logging (effect.debugLog only) -------------
                    function govLog(tag) {
                        const r = contentItem.mapToItem(container, 0, 0, contentItem.width, contentItem.height);
                        console.log("GOV " + JSON.stringify({
                            k: "win", tag: tag, t: Date.now(),
                            f: +container.f.toFixed(4), scroll: +container.scroll.toFixed(4),
                            cur: container.currentIndex, open: effect.activated, page: page.index,
                            id: String(window.internalId), cap: window.caption.slice(0, 24), cls: String(window.resourceClass), wtype: window.windowType, allDesk: window.onAllDesktops,
                            so: window.stackingOrder, z: z, hf: hoverFrameStyled,
                            x: +r.x.toFixed(1), y: +r.y.toFixed(1), w: +r.width.toFixed(1), h: +r.height.toFixed(1),
                            rx: window.x - window.output.geometry.x, ry: window.y - window.output.geometry.y,
                            rw: window.width, rh: window.height }));
                    }
                    Timer {
                        interval: 16
                        repeat: true
                        running: effect.debugLog && effect.visible && page.visible
                        onTriggered: parent.govLog("tick")
                    }
                    Connections {
                        target: effect
                        enabled: effect.debugLog
                        function onPartialActivationFactorChanged() {
                            if (!effect.activated && effect.partialActivationFactor === 0) {
                                govLog("final");
                            }
                        }
                    }
                }
                model: KWinComponents.WindowFilterModel {
                    activity: KWinComponents.Workspace.currentActivity
                    desktop: page.desktop
                    screenName: container.targetScreen.name
                    windowModel: KWinComponents.WindowModel {}
                    windowType: ~KWinComponents.WindowFilterModel.Dock &
                                ~KWinComponents.WindowFilterModel.Desktop &
                                ~KWinComponents.WindowFilterModel.Notification &
                                ~KWinComponents.WindowFilterModel.CriticalNotification
                }
                onActivated: effect.deactivate()
            }

            Timer {
                interval: 16
                repeat: true
                running: effect.debugLog && effect.visible && page.visible
                onTriggered: {
                    const r = heap.mapToItem(container, 0, 0, heap.width, heap.height);
                    console.log("GOV " + JSON.stringify({
                        k: "page", t: Date.now(), f: +container.f.toFixed(4),
                        scroll: +container.scroll.toFixed(4), cur: container.currentIndex,
                        page: page.index, sw: container.width, sh: container.height,
                        x: +r.x.toFixed(1), y: +r.y.toFixed(1), w: +r.width.toFixed(1), h: +r.height.toFixed(1),
                        count: heap.count, op: +page.opacity.toFixed(3),
                        card: [card.mapToItem(container, 0, 0, card.width, card.height)].map(c =>
                            [+c.x.toFixed(1), +c.y.toFixed(1), +c.width.toFixed(1), +c.height.toFixed(1)])[0] }));
                }
            }

            // Neighbouring pages: click empty space to switch to that workspace.
            // (A MouseArea, so the click doesn't also reach the close-on-click
            // handler behind it.)
            MouseArea {
                anchors.fill: cardRect
                z: -1
                enabled: !page.current
                onClicked: KWinComponents.Workspace.currentDesktop = page.desktop
            }

            // Drop a window dragged from another workspace to move it here.
            DropArea {
                id: pageDrop
                anchors.fill: cardRect
                enabled: !page.current
                keys: ["kwin-window"]
                onDropped: drag => {
                    drag.accept();
                    drag.source.desktops = [page.desktop];   // Drag.source is the KWin window
                }
            }
            // While a window from another workspace is dragged across this one,
            // swallow hover so this page's windows don't light up as if the
            // window were being dropped *onto* them.
            Item {
                anchors.fill: parent
                z: 5
                visible: container.dragPage >= 0 && container.dragPage !== page.index
                HoverHandler { blocking: true }
            }
        }
    }

    // ---- Panels: hidden while open, fade back in as the overview closes ------
    Repeater {
        model: KWinComponents.WindowFilterModel {
            activity: KWinComponents.Workspace.currentActivity
            desktop: KWinComponents.Workspace.currentDesktop
            screenName: container.targetScreen.name
            windowModel: KWinComponents.WindowModel {}
            windowType: KWinComponents.WindowFilterModel.Dock
        }
        KWinComponents.WindowThumbnail {
            wId: model.window.internalId
            x: model.window.x - container.targetScreen.geometry.x
            y: model.window.y - container.targetScreen.geometry.y
            width: model.window.width
            height: model.window.height
            z: 1
            opacity: 1 - container.f
            visible: opacity > 0
        }
    }
}
