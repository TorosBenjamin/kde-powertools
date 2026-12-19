// GNOME-style search results: matching apps as large icons, then one rounded
// card per other source (Files, Settings, Calculator...). Data: KRunner via
// Milou's ResultsModel (a flat list; rows carry a "category" role).
import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.milou as Milou

Item {
    id: view

    property string query
    signal activated()

    // KRunner's category name for the applications runner (en locale).
    readonly property string appCategory: "Applications"
    readonly property int maxApps: 6
    readonly property int maxRowsPerGroup: 5

    property var appItems: []     // [{row, text, icon}]
    property var groups: []       // [{name, items: [{row, text, subtext, icon}]}]
    property var flat: []         // navigation order: model rows
    property int current: 0

    Milou.ResultsModel {
        id: results
        queryString: view.query
        limit: 50
        onModelReset: view.scheduleRebuild()
        onRowsInserted: view.scheduleRebuild()
        onRowsRemoved: view.scheduleRebuild()
        onDataChanged: view.scheduleRebuild()
    }

    // Search plugins report one by one, ~20 model changes per keystroke. Each
    // rebuild re-creates the result items on KWin's main thread, so batch them
    // and skip the ones that change nothing visible.
    property bool stale: false
    property string signature: ""
    property string builtQuery: ""
    property int changes: 0       // model change signals received (test log)
    property int builds: 0        // times the result items were re-created (test log)
    Timer {
        id: rebuildTimer
        interval: 15
        onTriggered: view.rebuild()
    }
    function scheduleRebuild() {
        changes++;
        stale = true;
        if (!rebuildTimer.running) {
            rebuildTimer.start();
        }
    }

    function rebuild() {
        rebuildTimer.stop();
        stale = false;
        const apps = [], byCat = {}, order = [];
        for (let row = 0; row < results.rowCount(); row++) {
            const ix = results.index(row, 0);
            const item = {
                row: row,
                text: String(results.data(ix, Qt.DisplayRole) || ""),
                subtext: String(results.data(ix, Milou.ResultsModel.SubtextRole) || ""),
                icon: results.data(ix, Qt.DecorationRole),
            };
            const cat = String(results.data(ix, Milou.ResultsModel.CategoryRole) || "");
            if (cat === appCategory) {
                if (apps.length < maxApps) apps.push(item);
            } else {
                if (!(cat in byCat)) { byCat[cat] = []; order.push(cat); }
                if (byCat[cat].length < maxRowsPerGroup) byCat[cat].push(item);
            }
        }
        const newGroups = order.map(n => ({ name: n, items: byCat[n] }));
        const key = i => [i.row, i.text, i.subtext, String(i.icon)];
        const newSignature = JSON.stringify([apps.map(key), newGroups.map(g => [g.name, g.items.map(key)])]);
        const sameQuery = builtQuery === query;
        builtQuery = query;
        if (newSignature === signature) {
            if (!sameQuery) {
                current = 0;
            }
            return;
        }
        signature = newSignature;
        builds++;
        appItems = apps;
        groups = newGroups;
        flat = apps.map(a => a.row).concat(...groups.map(g => g.items.map(i => i.row)));
        // Late results for the same query must not move the highlight.
        current = sameQuery ? Math.max(0, Math.min(flat.length - 1, current)) : 0;
    }

    function navigate(key) {
        const step = (key === Qt.Key_Left || key === Qt.Key_Up) ? -1
                   : (key === Qt.Key_Right || key === Qt.Key_Down || key === Qt.Key_Tab) ? 1 : 0;
        if (step === 0 || flat.length === 0) {
            return false;
        }
        current = Math.max(0, Math.min(flat.length - 1, current + step));
        return true;
    }
    function run(row, text) {
        // The model may have changed since the items were built: never launch a
        // row that no longer holds what was clicked.
        if (stale && String(results.data(results.index(row, 0), Qt.DisplayRole) || "") !== text) {
            rebuild();
            return;
        }
        if (results.run(results.index(row, 0))) {
            view.activated();
        }
    }
    function runCurrent() {
        if (stale) {
            rebuild();
        }
        if (flat.length > 0) {
            run(flat[current], "");
        }
    }

    // Layout is computed by hand (no Row/Column): positioners never lay out
    // when this view is created after the overview opened (KWin's scene view
    // doesn't run their deferred layout pass), which stacked every section.
    readonly property real gap: Kirigami.Units.gridUnit
    readonly property real appCellW: Kirigami.Units.gridUnit * 8
    readonly property real appCellH: Kirigami.Units.gridUnit * 7.5
    readonly property real appRowH: appItems.length > 0 ? appCellH : 0
    readonly property real cardW: Math.min(Kirigami.Units.gridUnit * 36, width)
    readonly property real pad: Kirigami.Units.largeSpacing
    readonly property real headerH: Kirigami.Units.gridUnit * 1.5
    readonly property real rowH: Kirigami.Units.gridUnit * 2.5
    function cardHeight(g) {
        return pad * 2 + headerH + g.items.length * rowH;
    }
    // y of card i, below the app row
    function cardY(i) {
        let y = appRowH > 0 ? appRowH + gap : 0;
        for (let k = 0; k < i; k++) {
            y += cardHeight(groups[k]) + gap;
        }
        return y;
    }

    Flickable {
        anchors.fill: parent
        contentHeight: view.groups.length > 0 ? view.cardY(view.groups.length) : view.appRowH
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        // -- Apps: large icons ----------------------------------------------
        Item {
            id: appRow
            width: view.appItems.length * view.appCellW
            height: view.appRowH
            x: Math.round((view.width - width) / 2)
            visible: view.appItems.length > 0
            Repeater {
                model: view.appItems
                delegate: Item {
                    id: appCell
                    required property var modelData
                    required property int index
                    x: index * view.appCellW
                    width: view.appCellW
                    height: view.appCellH
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: Kirigami.Units.smallSpacing
                        radius: Kirigami.Units.cornerRadius * 3
                        color: Qt.alpha(Kirigami.Theme.textColor, 0.18)
                        visible: appHover.hovered || view.current === appCell.index
                    }
                    Kirigami.Icon {
                        id: appIcon
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: Kirigami.Units.largeSpacing * 2
                        width: Kirigami.Units.iconSizes.huge
                        height: width
                        source: appCell.modelData.icon
                    }
                    Text {
                        anchors.top: appIcon.bottom
                        anchors.topMargin: Kirigami.Units.smallSpacing
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: parent.width - Kirigami.Units.largeSpacing * 2
                        horizontalAlignment: Text.AlignHCenter
                        text: appCell.modelData.text
                        color: Kirigami.Theme.textColor
                        style: Text.Raised
                        styleColor: Qt.rgba(0, 0, 0, 0.35)
                        elide: Text.ElideRight
                        maximumLineCount: 2
                        wrapMode: Text.Wrap
                    }
                    HoverHandler { id: appHover; onHoveredChanged: if (hovered) view.current = appCell.index }
                    TapHandler { onTapped: view.run(appCell.modelData.row, appCell.modelData.text) }
                }
            }
        }

        // -- Other sources: one card each -----------------------------------
        Repeater {
            id: groupRepeater
            model: view.groups
            delegate: Rectangle {
                id: card
                required property var modelData
                required property int index
                // Navigation index of this card's first row.
                readonly property int base: view.appItems.length
                    + view.groups.slice(0, index).reduce((n, g) => n + g.items.length, 0)
                x: Math.round((view.width - width) / 2)
                y: view.cardY(index)
                width: view.cardW
                height: view.cardHeight(modelData)
                radius: Kirigami.Units.cornerRadius * 3
                color: Qt.alpha(Kirigami.Theme.backgroundColor, 0.6)

                Text {
                    x: view.pad + Kirigami.Units.smallSpacing
                    y: view.pad
                    height: view.headerH
                    verticalAlignment: Text.AlignVCenter
                    text: card.modelData.name
                    color: Qt.alpha(Kirigami.Theme.textColor, 0.7)
                    font.bold: true
                }
                Repeater {
                    model: card.modelData.items
                    delegate: Item {
                        id: rowItem
                        required property var modelData
                        required property int index
                        readonly property int nav: card.base + index
                        x: view.pad
                        y: view.pad + view.headerH + index * view.rowH
                        width: card.width - view.pad * 2
                        height: view.rowH
                        Rectangle {
                            anchors.fill: parent
                            radius: Kirigami.Units.cornerRadius * 2
                            color: Qt.alpha(Kirigami.Theme.textColor, 0.18)
                            visible: rowHover.hovered || view.current === rowItem.nav
                        }
                        Kirigami.Icon {
                            id: rowIcon
                            x: Kirigami.Units.smallSpacing
                            anchors.verticalCenter: parent.verticalCenter
                            width: Kirigami.Units.iconSizes.medium
                            height: width
                            source: rowItem.modelData.icon
                        }
                        Text {
                            id: rowTitle
                            anchors.left: rowIcon.right
                            anchors.leftMargin: Kirigami.Units.largeSpacing
                            anchors.right: parent.right
                            anchors.bottom: rowItem.modelData.subtext.length > 0 ? parent.verticalCenter : undefined
                            anchors.verticalCenter: rowItem.modelData.subtext.length > 0 ? undefined : parent.verticalCenter
                            text: rowItem.modelData.text
                            color: Kirigami.Theme.textColor
                            elide: Text.ElideRight
                        }
                        Text {
                            anchors.left: rowTitle.left
                            anchors.right: parent.right
                            anchors.top: parent.verticalCenter
                            text: rowItem.modelData.subtext
                            visible: text.length > 0
                            color: Qt.alpha(Kirigami.Theme.textColor, 0.6)
                            font: Kirigami.Theme.smallFont
                            elide: Text.ElideMiddle
                        }
                        HoverHandler { id: rowHover; onHoveredChanged: if (hovered) view.current = rowItem.nav }
                        TapHandler { onTapped: view.run(rowItem.modelData.row, rowItem.modelData.text) }
                    }
                }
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
            const box = it => {
                const r = it.mapToItem(null, 0, 0, it.width, it.height);
                return [+r.x.toFixed(1), +r.y.toFixed(1), +r.width.toFixed(1), +r.height.toFixed(1)];
            };
            const groups = [];
            for (let i = 0; i < groupRepeater.count; i++) {
                const c = groupRepeater.itemAt(i);
                if (c) groups.push({ name: c.modelData.name, n: c.modelData.items.length, rect: box(c) });
            }
            console.log("GOV " + JSON.stringify({
                k: "search", t: Date.now(), open: effect.activated, shown: view.parent.opacity > 0.01, query: view.query,
                apps: view.appItems.map(a => a.text), appRow: box(appRow),
                groups: groups, current: view.current, builds: view.builds, changes: view.changes }));
        }
    }
}
