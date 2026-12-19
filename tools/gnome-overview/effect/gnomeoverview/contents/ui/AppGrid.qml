// All applications A-Z as icon + name, in horizontal pages (GNOME-style).
// Data: Kicker's RootModel "All Applications" section. Kicker's AppsModel is
// empty outside a plasmoid, but RootModel's first row works anywhere.
import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.private.kicker as Kicker
import org.kde.plasma.private.sessions as Sessions

Item {
    id: grid

    signal activated()

    Kicker.RootModel {
        id: root
        autoPopulate: false
        flat: true
        sorted: true
        showSeparators: false
        showAllApps: true
        showRecentApps: false
        showRecentDocs: false
        showPowerSession: false
        Component.onCompleted: {
            const t0 = Date.now();
            refresh();
            if (effect.debugLog) {
                console.log("GOV " + JSON.stringify({ k: "ev", ev: "apps-refresh", t: Date.now(), ms: Date.now() - t0 }));
            }
        }
    }
    readonly property var apps: root.count > 0 ? root.modelForRow(0) : null
    readonly property int count: apps ? apps.count : 0

    readonly property real cellW: Kirigami.Units.gridUnit * 8
    readonly property real cellH: Kirigami.Units.gridUnit * 7.5
    readonly property real dotsH: Kirigami.Units.gridUnit * 2
    readonly property int columns: Math.max(1, Math.floor(width / cellW))
    readonly property int rows: Math.max(1, Math.floor((height - dotsH) / cellH))
    readonly property int perPage: columns * rows
    readonly property int pages: Math.max(1, Math.ceil(count / perPage))
    readonly property real marginX: Math.round((width - columns * cellW) / 2)

    property int page: 0
    property int current: -1      // keyboard highlight; -1 = none

    function setPage(p) {
        page = Math.max(0, Math.min(pages - 1, p));
    }
    function navigate(key) {
        const step = key === Qt.Key_Left ? -1 : key === Qt.Key_Right ? 1
                   : key === Qt.Key_Up ? -columns : key === Qt.Key_Down ? columns : 0;
        if (step === 0 || count === 0) {
            return false;
        }
        current = current < 0 ? page * perPage : Math.max(0, Math.min(count - 1, current + step));
        setPage(Math.floor(current / perPage));
        return true;
    }
    function launch(i) {
        if (apps && i >= 0 && i < count) {
            apps.trigger(i, "", null);
            grid.activated();
        }
    }
    function launchCurrent() {
        launch(current >= 0 ? current : page * perPage);
    }
    function reset() {
        page = 0;
        current = -1;
    }

    WheelHandler {
        property real acc: 0
        onWheel: event => {
            acc += event.angleDelta.y !== 0 ? event.angleDelta.y : event.angleDelta.x;
            if (Math.abs(acc) >= 120) {
                grid.setPage(grid.page + (acc < 0 ? 1 : -1));
                acc = 0;
            }
        }
    }

    Item {
        id: strip
        width: grid.width * grid.pages
        height: grid.height - grid.dotsH
        x: -grid.page * grid.width
        Behavior on x {
            NumberAnimation { duration: effect.animationDuration; easing.type: Easing.OutCubic }
        }

        Repeater {
            id: cellsRepeater
            model: grid.apps
            delegate: Item {
                id: cell
                required property int index
                required property var model
                readonly property int p: Math.floor(index / grid.perPage)
                readonly property int r: index % grid.perPage
                x: p * grid.width + grid.marginX + (r % grid.columns) * grid.cellW
                y: Math.floor(r / grid.columns) * grid.cellH
                width: grid.cellW
                height: grid.cellH

                Rectangle {
                    anchors.fill: parent
                    anchors.margins: Kirigami.Units.smallSpacing
                    radius: Kirigami.Units.cornerRadius * 3
                    color: Qt.alpha(Kirigami.Theme.textColor, 0.18)
                    visible: hover.hovered || grid.current === cell.index
                }
                Kirigami.Icon {
                    id: icon
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: Kirigami.Units.largeSpacing * 2
                    width: Kirigami.Units.iconSizes.huge
                    height: width
                    source: cell.model.decoration
                }
                Text {
                    anchors.top: icon.bottom
                    anchors.topMargin: Kirigami.Units.smallSpacing
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: parent.width - Kirigami.Units.largeSpacing * 2
                    horizontalAlignment: Text.AlignHCenter
                    text: cell.model.display
                    color: Kirigami.Theme.textColor
                    style: Text.Raised
                    styleColor: Qt.rgba(0, 0, 0, 0.35)
                    elide: Text.ElideRight
                    maximumLineCount: 2
                    wrapMode: Text.Wrap
                }
                HoverHandler { id: hover }
                TapHandler { onTapped: grid.launch(cell.index) }
            }
        }
    }

    // Session buttons, bottom right. Log out / restart / shut down go through
    // Plasma's usual confirmation screen.
    Sessions.SessionManagement { id: session }
    readonly property var powerActions: [
        { name: "Sleep", icon: "system-suspend", can: session.canSuspend, run: () => session.suspend() },
        { name: "Log Out", icon: "system-log-out", can: session.canLogout, run: () => session.requestLogout() },
        { name: "Restart", icon: "system-reboot", can: session.canReboot, run: () => session.requestReboot() },
        { name: "Shut Down", icon: "system-shutdown", can: session.canShutdown, run: () => session.requestShutdown() },
    ].filter(a => a.can)
    Item {
        id: powerBar
        property string hoveredName: ""
        width: grid.powerActions.length * grid.dotsH
        height: grid.dotsH
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        Text {
            anchors.right: parent.left
            anchors.rightMargin: Kirigami.Units.largeSpacing
            anchors.verticalCenter: parent.verticalCenter
            text: powerBar.hoveredName
            color: Kirigami.Theme.textColor
            style: Text.Raised
            styleColor: Qt.rgba(0, 0, 0, 0.35)
        }
        Repeater {
            id: powerRepeater
            model: grid.powerActions
            delegate: Item {
                id: powerButton
                required property var modelData
                required property int index
                x: index * grid.dotsH
                width: grid.dotsH
                height: grid.dotsH
                Rectangle {
                    anchors.fill: parent
                    radius: width / 2
                    color: Qt.alpha(Kirigami.Theme.textColor, 0.18)
                    visible: powerHover.hovered
                }
                Kirigami.Icon {
                    anchors.centerIn: parent
                    width: Kirigami.Units.iconSizes.smallMedium
                    height: width
                    source: powerButton.modelData.icon
                }
                HoverHandler {
                    id: powerHover
                    onHoveredChanged: {
                        if (hovered) {
                            powerBar.hoveredName = powerButton.modelData.name;
                        } else if (powerBar.hoveredName === powerButton.modelData.name) {
                            powerBar.hoveredName = "";
                        }
                    }
                }
                TapHandler {
                    onTapped: {
                        grid.activated();   // close the overview first
                        powerButton.modelData.run();
                    }
                }
            }
        }
    }

    // Page dots. Positioned by hand: Row/Column don't lay out in views created
    // after the overview opened (see SearchView.qml).
    Item {
        id: dots
        readonly property real dot: Kirigami.Units.largeSpacing * 1.5
        readonly property real step: dot + Kirigami.Units.largeSpacing
        width: grid.pages * step - Kirigami.Units.largeSpacing
        height: dot
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Kirigami.Units.largeSpacing
        visible: grid.pages > 1
        Repeater {
            model: grid.pages
            delegate: Rectangle {
                required property int index
                x: index * parent.step
                width: parent.dot
                height: width
                radius: width / 2
                color: Qt.alpha(Kirigami.Theme.textColor, index === grid.page ? 0.9 : 0.35)
                TapHandler { onTapped: grid.setPage(parent.index) }
            }
        }
    }

    // ---- Test harness logging (effect.debugLog only) -------------------------
    Timer {
        interval: 500
        repeat: true
        // Runs while the overview is up (not only while this view is visible),
        // so a view that fails to appear is reported rather than just silent.
        running: effect.debugLog && effect.visible
        onTriggered: {
            const r = grid.mapToItem(null, 0, 0, grid.width, grid.height);
            const cells = [];
            for (let i = 0; i < cellsRepeater.count; i++) {
                const c = cellsRepeater.itemAt(i);
                if (c) {
                    cells.push([+c.x.toFixed(1), +c.y.toFixed(1), c.width, c.height, c.p]);
                }
            }
            const box = i => { const b = i.mapToItem(null, 0, 0, i.width, i.height); return [b.x, b.y, b.width, b.height]; };
            const power = [];
            for (let i = 0; i < powerRepeater.count; i++) {
                const b = powerRepeater.itemAt(i);
                if (b) {
                    power.push({ name: b.modelData.name, rect: box(b) });
                }
            }
            console.log("GOV " + JSON.stringify({
                power: power, dots: box(dots), enabled: grid.enabled, k: "grid", t: Date.now(), open: effect.activated, shown: grid.parent.opacity > 0.01, count: grid.count,
                perPage: grid.perPage, pages: grid.pages, page: grid.page,
                w: grid.width, h: strip.height, sw: grid.Window.width, sh: grid.Window.height,
                rect: [+r.x.toFixed(1), +r.y.toFixed(1), +r.width.toFixed(1), +r.height.toFixed(1)],
                cells: cells }));
        }
    }
}
