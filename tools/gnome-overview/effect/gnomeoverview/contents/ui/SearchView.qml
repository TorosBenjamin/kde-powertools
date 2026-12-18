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
        onModelReset: view.rebuild()
        onRowsInserted: view.rebuild()
        onRowsRemoved: view.rebuild()
        onDataChanged: view.rebuild()
    }

    function rebuild() {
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
        appItems = apps;
        groups = order.map(n => ({ name: n, items: byCat[n] }));
        flat = apps.map(a => a.row).concat(...groups.map(g => g.items.map(i => i.row)));
        current = 0;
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
    function run(row) {
        if (results.run(results.index(row, 0))) {
            view.activated();
        }
    }
    function runCurrent() {
        if (flat.length > 0) {
            run(flat[current]);
        }
    }

    Flickable {
        anchors.fill: parent
        contentHeight: column.height
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: column
            width: parent.width
            spacing: Kirigami.Units.gridUnit

            // -- Apps: large icons ------------------------------------------
            Row {
                id: appRow
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Kirigami.Units.largeSpacing
                visible: view.appItems.length > 0
                Repeater {
                    model: view.appItems
                    delegate: Item {
                        id: appCell
                        required property var modelData
                        required property int index
                        width: Kirigami.Units.gridUnit * 8
                        height: Kirigami.Units.gridUnit * 7.5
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
                        TapHandler { onTapped: view.run(appCell.modelData.row) }
                    }
                }
            }

            // -- Other sources: one card each -------------------------------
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
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(Kirigami.Units.gridUnit * 36, view.width)
                    height: cardColumn.height + Kirigami.Units.largeSpacing * 2
                    radius: Kirigami.Units.cornerRadius * 3
                    color: Qt.alpha(Kirigami.Theme.backgroundColor, 0.6)

                    Column {
                        id: cardColumn
                        x: Kirigami.Units.largeSpacing
                        y: Kirigami.Units.largeSpacing
                        width: parent.width - Kirigami.Units.largeSpacing * 2
                        spacing: Kirigami.Units.smallSpacing

                        Text {
                            text: card.modelData.name
                            color: Qt.alpha(Kirigami.Theme.textColor, 0.7)
                            font.bold: true
                            leftPadding: Kirigami.Units.smallSpacing
                        }
                        Repeater {
                            model: card.modelData.items
                            delegate: Item {
                                id: rowItem
                                required property var modelData
                                required property int index
                                readonly property int nav: card.base + index
                                width: cardColumn.width
                                height: Kirigami.Units.gridUnit * 2.5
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
                                Column {
                                    anchors.left: rowIcon.right
                                    anchors.leftMargin: Kirigami.Units.largeSpacing
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    Text {
                                        width: parent.width
                                        text: rowItem.modelData.text
                                        color: Kirigami.Theme.textColor
                                        elide: Text.ElideRight
                                    }
                                    Text {
                                        width: parent.width
                                        text: rowItem.modelData.subtext
                                        visible: text.length > 0
                                        color: Qt.alpha(Kirigami.Theme.textColor, 0.6)
                                        font: Kirigami.Theme.smallFont
                                        elide: Text.ElideMiddle
                                    }
                                }
                                HoverHandler { id: rowHover; onHoveredChanged: if (hovered) view.current = rowItem.nav }
                                TapHandler { onTapped: view.run(rowItem.modelData.row) }
                            }
                        }
                    }
                }
            }
        }
    }

    // ---- Test harness logging (effect.debugLog only) -------------------------
    Timer {
        interval: 500
        repeat: true
        running: effect.debugLog && view.visible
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
                k: "search", t: Date.now(), open: effect.activated, query: view.query,
                apps: view.appItems.map(a => a.text), appRow: box(appRow),
                groups: groups, current: view.current }));
        }
    }
}
