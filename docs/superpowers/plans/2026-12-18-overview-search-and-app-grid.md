# Overview search and app grid Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Replace the overview's stock Milou list with GNOME-style search results, and add an A–Z paged app grid as a mode of the overview opened with Super+A.

**Architecture:** Two new self-contained QML views in the existing declarative KWin effect (`SearchView.qml`, `AppGrid.qml`). `ScreenView.qml` hosts them and routes keys; `main.qml` gains a `mode` property and a second shortcut. The data comes from Plasma's own models: Milou's `ResultsModel` (KRunner) for search, and Kicker's `RootModel` "All Applications" section for apps. The nested-KWin harness gets three new scenarios.

**Tech Stack:** QML (Qt 6.12), KWin 6.8 declarative effects, `org.kde.milou`, `org.kde.plasma.private.kicker`, Kirigami; bash + Python test harness.

**Spec:** `docs/superpowers/specs/2026-12-18-overview-search-and-app-grid-design.md`

---

## Facts established before planning (spike, 2026-12-18)

Both were checked in a nested KWin with a throwaway declarative script:

- `Milou.ResultsModel { queryString: "konsole" }` works in KWin's QML engine. It returns a flat list with roles `display`, `decoration`, `subtext` and `category`. The app matches have `category === "Applications"`. Run a row with `model.run(model.index(row, 0))`.
- `Kicker.AppsModel { flat: true }` returns **0 rows** outside a plasmoid. Do not use it.
- `Kicker.RootModel { autoPopulate: false; flat: true; sorted: true; showSeparators: false; showAllApps: true; showRecentApps: false; showRecentDocs: false; showPowerSession: false }` followed by `refresh()` works: row 0 is "All Applications". `root.modelForRow(0)` is a model with 89 apps, sorted A–Z. Launch with `trigger(row, "", null)`.
- Deviation from the spec: the `DebugMode` hook is not needed, because modes can be driven through the real shortcuts with `invokeShortcut` over D-Bus. Only `DebugQuery` is needed (typing cannot be injected).

## Conventions every task relies on

- Working copy: `~/kde-powertools` on branch `gnome-workflow`. All paths below are relative to `tools/gnome-overview/`.
- Run tests with `test/govtest.sh [scenario...]`. It reinstalls the effect from this checkout into the user's KWin package directory; the live session only picks it up after a re-login. **Never** `pkill -f` a pattern that appears in your own command line: it kills your shell (exit 144).
- Debug logging: when `effect.debugLog` is true, components log `console.log("GOV " + JSON.stringify({...}))`. `check.py` parses every `GOV {` line into `samples`.
- Mutation validation: after a new check passes, temporarily break the property it guards, confirm the check FAILs, then restore with `git checkout -- <file>`.

## File structure

| File | Responsibility |
|---|---|
| `effect/gnomeoverview/contents/ui/main.qml` (modify) | `mode` property; `GnomeOverviewApps` shortcut (Meta+A); state logging. |
| `effect/gnomeoverview/contents/ui/SearchView.qml` (create) | GNOME-style results: app icon row plus category cards; keyboard highlight; logging. |
| `effect/gnomeoverview/contents/ui/AppGrid.qml` (create) | A–Z paged app grid; keyboard and wheel paging; launching; logging. |
| `effect/gnomeoverview/contents/ui/ScreenView.qml` (modify) | Hosts the views; hides workspaces outside workspaces mode; routes keys and wheel; removes the Milou list. |
| `effect/gnomeoverview/contents/config/main.xml` (modify) | `DebugQuery` entry. |
| `test/govtest.sh` (modify) | `inv` takes a shortcut name; scenarios `search`, `apps`, `modes`. |
| `test/check.py` (modify) | Checks for the new scenarios; workspace-only checks skipped in non-workspace scenarios. |
| `README.md`, `install.sh` (modify) | Super+A documentation and dashboard conflict note. |

---

### Task 1: Modes and the Super+A shortcut

**Files:**
- Modify: `effect/gnomeoverview/contents/ui/main.qml`
- Modify: `test/govtest.sh`
- Modify: `test/check.py`

- [ ] **Step 1: Write the failing test (scenario `modes`)**

In `test/govtest.sh`, make `inv` accept a shortcut name. Replace

```bash
    inv() { timeout 5 gdbus call --session --dest org.kde.kglobalaccel --object-path /component/kwin \
              --method org.kde.kglobalaccel.Component.invokeShortcut GnomeOverview >/dev/null; }
```

with

```bash
    inv() { timeout 5 gdbus call --session --dest org.kde.kglobalaccel --object-path /component/kwin \
              --method org.kde.kglobalaccel.Component.invokeShortcut "${1:-GnomeOverview}" >/dev/null; }
```

Add to the `case $sc in` block:

```bash
    modes) PREP="$HERE/prep-maximized.js"; MID="" ;;
```

Add `modes` to `SCENARIOS=(...)` and to the usage comment. In the session script, replace the line `    if [ "$SC" = afterswitch ]; then` with:

```bash
    if [ "$SC" = modes ]; then
      # Super+A (open apps), Super (close), Super (open workspaces),
      # Super+A (switch to apps), Super+A (close).
      mark open
      inv GnomeOverviewApps; sleep 1.5
      inv GnomeOverview;     sleep 1.5
      inv GnomeOverview;     sleep 1.5
      inv GnomeOverviewApps; sleep 1.5
      mark close
      inv GnomeOverviewApps; sleep 3
      mark end
    elif [ "$SC" = afterswitch ]; then
```

In `test/check.py`, just before `if scenario == "afterswitch":`, add:

```python
if scenario == "modes":
    states = [("closed" if not s["open"] else s["mode"]) for s in samples
              if s["k"] == "ev" and s["ev"] == "state"]
    want = ["apps", "closed", "workspaces", "apps", "closed"]
    check("modes: Super / Super+A transitions", states == want, f"got {states}, want {want}")
```

The "modes" scenario also runs the generic checks that follow (close geometry and so on). Keep them.

- [ ] **Step 2: Run it to verify it fails**

Run: `test/govtest.sh modes`
Expected: `FAIL  modes: Super / Super+A transitions  -- got [], want [...]`. No `state` events exist yet, and the `GnomeOverviewApps` shortcut is unknown.

- [ ] **Step 3: Implement modes in `main.qml`**

Add after `property bool activated: false`:

```qml
    // What the overview shows: "workspaces" (Super) or "apps" (Super+A).
    // Typing shows search on top of either; clearing it returns to this mode.
    property string mode: "workspaces"
```

Replace the existing `toggle()` and add the apps toggle and state logging:

```qml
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
```

Add a second shortcut next to the existing `ShortcutHandler`:

```qml
    KWinComponents.ShortcutHandler {
        name: "GnomeOverviewApps"
        text: "Toggle GNOME-style App Grid"
        sequence: "Meta+A"
        onActivated: effect.toggleApps()
    }
```

- [ ] **Step 4: Run the test to verify it passes**

Run: `test/govtest.sh modes`
Expected: `PASS  modes: Super / Super+A transitions`. The generic checks also pass. The workspace-card checks may FAIL here, because pages are not hidden yet. That is expected and handled in Task 4, so only the `modes:` line must pass now.

- [ ] **Step 5: Mutation-check, then commit**

Temporarily change `} else if (mode === "apps") {` to `} else if (false) {`. Run `test/govtest.sh modes` and expect the `modes:` check to FAIL. Restore with `git checkout -- effect/gnomeoverview/contents/ui/main.qml`, then re-apply Step 3 if needed.

```bash
git add effect test && git commit -m "gnome-overview: mode property and Super+A shortcut"
```

---

### Task 2: AppGrid.qml

**Files:**
- Create: `effect/gnomeoverview/contents/ui/AppGrid.qml`
- Modify: `test/govtest.sh`, `test/check.py`

- [ ] **Step 1: Write the failing test (scenario `apps`)**

`govtest.sh`: add the case `apps) PREP="$HERE/prep-maximized.js"; MID="" ;;`, add `apps` to `SCENARIOS` and the usage comment, and add a branch before `afterswitch`:

```bash
    elif [ "$SC" = apps ]; then
      mark open;  inv GnomeOverviewApps; sleep 3
      mark close; inv GnomeOverviewApps; sleep 3
      mark end
```

`check.py`: add before the `modes` block:

```python
if scenario == "apps":
    grids = [s for s in samples if s["k"] == "grid" and s["open"]]
    if not grids:
        check("apps: grid shown", False, "no grid samples")
    else:
        g = grids[-1]
        cells = g["cells"]   # [x, y, w, h, page] in grid coordinates
        check("apps: every app has a cell", g["count"] > 0 and len(cells) == g["count"],
              f"{len(cells)} cells for {g['count']} apps")
        overlaps = [(a, b) for i, a in enumerate(cells) for b in cells[i + 1:]
                    if a[4] == b[4] and a[0] < b[0] + b[2] and b[0] < a[0] + a[2]
                    and a[1] < b[1] + b[3] and b[1] < a[1] + a[3]]
        check("apps: cells on a page don't overlap", not overlaps,
              f"{len(overlaps)} overlapping pairs" if overlaps else "")
        outside = [c for c in cells if not (c[4] * g["w"] - TOL <= c[0] and
                   c[0] + c[2] <= (c[4] + 1) * g["w"] + TOL and 0 <= c[1] and c[1] + c[3] <= g["h"] + TOL)]
        check("apps: every cell inside its page", not outside,
              f"{len(outside)} cells outside, e.g. {outside[0]}" if outside else "")
        gx, gy, gw, gh = g["rect"]
        check("apps: grid inside the screen", gx >= 0 and gy >= 0 and gx + gw <= g["sw"] + TOL
              and gy + gh <= g["sh"] + TOL, f"grid rect {g['rect']} on {g['sw']}x{g['sh']}")
        check("apps: pages tile the width",
              g["pages"] == -(-g["count"] // g["perPage"]), f"{g['pages']} pages for {g['count']} apps at {g['perPage']}/page")
```

- [ ] **Step 2: Run to verify it fails**

Run: `test/govtest.sh apps`
Expected: `FAIL  apps: grid shown  -- no grid samples`.

- [ ] **Step 3: Create `AppGrid.qml`**

```qml
// All applications A-Z as icon + name, in horizontal pages (GNOME-style).
// Data: Kicker's RootModel "All Applications" section. Kicker's AppsModel is
// empty outside a plasmoid, but RootModel's first row works anywhere.
import QtQuick
import org.kde.kirigami as Kirigami
import org.kde.plasma.private.kicker as Kicker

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
        Component.onCompleted: refresh()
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

    Row {
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Kirigami.Units.largeSpacing
        spacing: Kirigami.Units.largeSpacing
        visible: grid.pages > 1
        Repeater {
            model: grid.pages
            delegate: Rectangle {
                required property int index
                width: Kirigami.Units.largeSpacing * 1.5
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
        running: effect.debugLog && grid.visible
        onTriggered: {
            const r = grid.mapToItem(null, 0, 0, grid.width, grid.height);
            const cells = [];
            for (let i = 0; i < cellsRepeater.count; i++) {
                const c = cellsRepeater.itemAt(i);
                if (c) {
                    cells.push([+c.x.toFixed(1), +c.y.toFixed(1), c.width, c.height, c.p]);
                }
            }
            console.log("GOV " + JSON.stringify({
                k: "grid", t: Date.now(), open: effect.activated, count: grid.count,
                perPage: grid.perPage, pages: grid.pages, page: grid.page,
                w: grid.width, h: strip.height, sw: grid.Window.width, sh: grid.Window.height,
                rect: [+r.x.toFixed(1), +r.y.toFixed(1), +r.width.toFixed(1), +r.height.toFixed(1)],
                cells: cells }));
        }
    }
}
```

Host it temporarily in `ScreenView.qml`, so this task's test can run. Task 4 finalizes visibility and keys. Add after the search field block:

```qml
    // ---- App grid (Super+A) ----------------------------------------------------
    AppGrid {
        id: appGrid
        x: Kirigami.Units.gridUnit * 2
        y: container.contentTop
        width: parent.width - Kirigami.Units.gridUnit * 4
        height: parent.height - y - Kirigami.Units.gridUnit
        visible: opacity > 0
        opacity: effect.activated && effect.mode === "apps" && !container.searching ? container.f : 0
        Behavior on opacity { NumberAnimation { duration: Kirigami.Units.shortDuration } }
        onActivated: effect.deactivate()
        Connections {
            target: effect
            function onActivatedChanged() { if (effect.activated) appGrid.reset(); }
        }
    }
```

- [ ] **Step 4: Run to verify it passes**

Run: `test/govtest.sh apps`
Expected: all five `apps:` checks PASS, with a non-zero count (about 89 on the dev machine).

- [ ] **Step 5: Mutation-check, then commit**

In the cell delegate change `height: grid.cellH` to `height: grid.cellH * 1.5` and expect `apps: cells on a page don't overlap` to FAIL. Change `x: p * grid.width + ...` to `x: grid.marginX + ...` and expect `apps: every cell inside its page` to FAIL. Restore both.

```bash
git add effect test && git commit -m "gnome-overview: A-Z paged app grid"
```

---

### Task 3: SearchView.qml

**Files:**
- Create: `effect/gnomeoverview/contents/ui/SearchView.qml`
- Modify: `effect/gnomeoverview/contents/config/main.xml`
- Modify: `effect/gnomeoverview/contents/ui/ScreenView.qml` (debug query hook)
- Modify: `test/govtest.sh`, `test/check.py`

- [ ] **Step 1: Write the failing test (scenario `search`)**

`main.xml`, inside `<group name="">`:

```xml
        <!-- Test harness only: text typed into the search field on open. -->
        <entry name="DebugQuery" type="String">
            <default></default>
        </entry>
```

`govtest.sh`:
- Add the case `search) PREP="$HERE/prep-maximized.js"; MID="" ;;` and add `search` to `SCENARIOS` and the usage comment.
- After the `ShowWorkspaceStrip` kwriteconfig line, add:

  ```bash
  kwriteconfig6 --file "$OUT/config/kwinrc" --group Effect-gnomeoverview --key DebugQuery \
    "$([ "$sc" = search ] && echo konsole || echo '')"
  ```
- `search` uses the default open/close branch, so no new session branch is needed.

`check.py`, before the `apps` block:

```python
if scenario == "search":
    ss = [s for s in samples if s["k"] == "search" and s["open"] and s["query"]]
    if not ss:
        check("search: results shown", False, "no search samples")
    else:
        s = ss[-1]
        check("search: Konsole is the first app", s["apps"][:1] == ["Konsole"], f"app row {s['apps']}")
        boxes = [g["rect"] for g in s["groups"]] + ([s["appRow"]] if s["apps"] else [])
        overlaps = [(a, b) for i, a in enumerate(boxes) for b in boxes[i + 1:]
                    if a[0] < b[0] + b[2] and b[0] < a[0] + a[2] and a[1] < b[1] + b[3] and b[1] < a[1] + a[3]]
        check("search: sections don't overlap", not overlaps, f"{overlaps[:1]}" if overlaps else "")
        check("search: highlight starts on the first item", s["current"] == 0, f"current={s['current']}")
```

- [ ] **Step 2: Run to verify it fails**

Run: `test/govtest.sh search`
Expected: `FAIL  search: results shown  -- no search samples`.

- [ ] **Step 3: Create `SearchView.qml`**

```qml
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
```

In `ScreenView.qml`, delete the whole `// ---- Search results ...` `Rectangle { id: resultsCard ... }` block and the `import org.kde.milou as Milou` line. Add in their place:

```qml
    // ---- Search results (replace the windows / app grid while typing) --------
    SearchView {
        id: searchView
        x: Kirigami.Units.gridUnit * 2
        y: container.contentTop
        width: parent.width - Kirigami.Units.gridUnit * 4
        height: parent.height - y - Kirigami.Units.gridUnit
        query: searchField.text
        visible: opacity > 0
        opacity: container.searching ? container.f : 0
        Behavior on opacity { NumberAnimation { duration: Kirigami.Units.shortDuration } }
        onActivated: effect.deactivate()
    }
```

In the search field's `Keys.onPressed`, replace the Enter branch and the navigation branch:

```qml
            } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
                if (container.searching) {
                    searchView.runCurrent();
                }
                event.accepted = true;
            } else if (container.searching && searchView.navigate(event.key)) {
                event.accepted = true;
            }
```

Debug query hook: in the existing `Connections { target: effect; function onActivatedChanged() ... }`, after `searchField.text = "";` add:

```qml
                if (effect.debugLog && effect.configuration.DebugQuery) {
                    searchField.text = effect.configuration.DebugQuery;
                }
```

- [ ] **Step 4: Run to verify it passes**

Run: `test/govtest.sh search`
Expected: the three `search:` checks PASS, and the app row starts with `Konsole`.

- [ ] **Step 5: Mutation-check, then commit**

Change `if (cat === appCategory)` to `if (false)` and expect `search: Konsole is the first app` to FAIL. Change the results `Column`'s `spacing: Kirigami.Units.gridUnit` to `spacing: -Kirigami.Units.gridUnit * 4` and expect `search: sections don't overlap` to FAIL. Restore both.

```bash
git add effect test && git commit -m "gnome-overview: GNOME-style search results"
```

---

### Task 4: Hide workspaces outside workspaces mode; route keys and wheel

**Files:**
- Modify: `effect/gnomeoverview/contents/ui/ScreenView.qml`
- Modify: `test/check.py`

- [ ] **Step 1: Write the failing test**

`check.py`: the workspace-only checks must not run in app or search scenarios. Near the top, after `results = []`, add:

```python
WORKSPACE_SCENARIOS = {"stack", "switch", "doubletap", "afterswitch", "nostrip"}
```

Wrap the bodies of the "# 6. Workspace card" block and the "# 5. Neighbouring workspaces" block in `if scenario in WORKSPACE_SCENARIOS:` (indent them).

Add a check, placed before `if scenario == "search":`, that workspace pages are hidden while another mode is open:

```python
if scenario in ("apps", "search"):
    shown = [s for s in pages if s["t"] < marks["close"] and s["f"] == 1 and s.get("op", 1) > 0.01]
    check(f"{scenario}: workspaces hidden", not shown, f"{len(shown)} visible page samples while open")
```

In `ScreenView.qml`'s page `Timer` log, add `op: +page.opacity.toFixed(3),` to the logged object (after `count: heap.count,`).

- [ ] **Step 2: Run to verify it fails**

Run: `test/govtest.sh apps search`
Expected: `FAIL  apps: workspaces hidden` and `FAIL  search: workspaces hidden`.

- [ ] **Step 3: Implement**

In `ScreenView.qml`, add next to `searching`:

```qml
    // Workspaces are hidden while the app grid or search is up, but always
    // shown while closing, so windows still animate back to their places.
    readonly property bool workspacesHidden: effect.activated && (searching || effect.mode !== "workspaces")
```

In the page delegate, replace `opacity: container.searching ? 0 : 1` with:

```qml
            opacity: container.workspacesHidden ? 0 : 1
            scale: container.workspacesHidden ? 0.95 : 1
            Behavior on scale { NumberAnimation { duration: Kirigami.Units.shortDuration } }
```

Strip: replace `opacity: container.f` in the `Row { id: strip ... }` with `opacity: container.workspacesHidden ? 0 : container.f` and add `Behavior on opacity { NumberAnimation { duration: Kirigami.Units.shortDuration } }`.

Wheel: change the overview `WheelHandler`'s `enabled: !container.searching` to `enabled: !container.workspacesHidden`.

Keys: in `container`'s `Keys.onPressed`, replace the Left/Right and Enter branches with:

```qml
        } else if (effect.mode === "apps" && appGrid.navigate(event.key)) {
            // arrows move through the app grid
        } else if (event.key === Qt.Key_Left || event.key === Qt.Key_Right) {
            switchDesktop(event.key === Qt.Key_Left ? -1 : 1);
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) {
            if (effect.mode === "apps") {
                appGrid.launchCurrent();
            } else {
                effect.deactivate();
            }
```

- [ ] **Step 4: Run the whole suite**

Run: `test/govtest.sh`
Expected: every scenario (stack switch doubletap afterswitch nostrip modes apps search) prints only PASS lines.

- [ ] **Step 5: Mutation-check, then commit**

Change `workspacesHidden: effect.activated && (...)` to `workspacesHidden: false` and expect both `workspaces hidden` checks to FAIL. Restore.

```bash
git add effect test && git commit -m "gnome-overview: hide workspaces in app/search modes, route keys"
```

---

### Task 5: Super+A on the live system, docs

**Files:**
- Modify: `README.md`, `install.sh`

- [ ] **Step 1: README**

Add to the feature list in `README.md`:

```markdown
- **Super+A** opens the overview on an app grid: every application A–Z in
  pages (scroll or ←/→ to page, click or Enter to launch). Super+A again or Esc
  closes it; Super switches to the workspaces.
- Search shows matching apps as large icons first, then results from other
  sources (files, settings, calculator…) in cards. Arrow keys move the
  highlight, Enter runs it.
```

Add under Install:

```markdown
If Plasma's Application Dashboard widget owns Meta+A, the effect's default
binding is refused. Remove the widget or its shortcut, then set
"Toggle GNOME-style App Grid" to Meta+A in System Settings → Shortcuts → KWin.
```

- [ ] **Step 2: install.sh**

After the ModifierOnlyShortcuts block, add a warning:

```bash
if grep -q 'org.kde.plasma.kickerdash' "${XDG_CONFIG_HOME:-$HOME/.config}/plasma-org.kde.plasma.desktop-appletsrc" 2>/dev/null; then
    warn "an Application Dashboard widget is in your panel; if it uses Meta+A, Super+A won't reach the app grid (see README)"
fi
```

- [ ] **Step 3: Commit and push**

```bash
git add README.md install.sh && git commit -m "gnome-overview: document Super+A and search" && git push
```

- [ ] **Step 4: Live-system handover (needs the user)**

These change the user's panel, so confirm with them before running.

Remove the dashboard widget (applet id 27 on the dev machine) via plasmashell scripting. Avoid `\n` in the script, because gdbus turns it into a real newline:

```bash
gdbus call --session --dest org.kde.plasmashell --object-path /PlasmaShell \
  --method org.kde.PlasmaShell.evaluateScript \
  'panels().forEach(p => p.widgets().forEach(w => { if (w.type === "org.kde.plasma.kickerdash") w.remove(); }));'
```

After the user's next re-login, bind the app grid if the default was refused:

```bash
gdbus call --session --dest org.kde.kglobalaccel --object-path /kglobalaccel \
  --method org.kde.KGlobalAccel.setForeignShortcutKeys \
  "['kwin','GnomeOverviewApps','KWin','Toggle GNOME-style App Grid']" \
  "[([$((0x10000000 + 0x41)),0,0,0],)]"
```

Verify with `shortcutKeys` that it returns `[([268435521, 0, 0, 0],)]`.

---

## Self-review notes

- **Spec coverage:**
  - Modes table → Task 1 (Super, Super+A in all states), with typing, clearing and Esc covered by the existing search-field logic plus Task 4.
  - App grid → Task 2. Search → Task 3. Workspace fade/scale → Task 4. Super+A move-off → Task 5. Tests per scenario → Tasks 1–4.
  - Esc-from-search returning to the origin mode is existing behaviour (text cleared → `searching` false → `mode` unchanged) and is not automatically tested, because Esc can't be injected.
- **Known limitation:** `appCategory` is the English string "Applications". On a non-English locale the app row stays empty and apps show as a normal card. This is acceptable for now and documented here.

## Deviations found while executing (2026-12-18)

- **Lazy, asynchronous loading.** `AppGrid` and `SearchView` are hosted in `Loader`s: the grid is created on Super+A (asynchronous) and search on the first keystroke. Creating 89 icons up front delayed every plain Super open by ~340 ms; with the loaders it is ~27 ms.
- **No Row/Column positioners in lazily created views.** In views created after the overview opened, positioners never laid out. Every search section stacked at the top and the app row was 0 × 0, so layout is computed by hand. A new check, "search: app row is laid out", guards this.
- **No page scaling in app/search modes.** Scaling a page that contains KWin's `WindowHeap` froze KWin. The pages only fade.
- **Mutations adjusted.** "cellH × 2" became "cell height × 1.5". The card `y: 0` mutation (a Column ignores it) was replaced first by negative spacing, then by a negative `gap`.
- **Harness changes.**
  - `--virtual` backend: a windowed nested KWin stops getting frames when its window is hidden, which freezes all QML timers.
  - Each shortcut press waits for the matching event in the log, because Plasma components in the bare session can block KWin for seconds on missing D-Bus services.
  - "ends closed" is measured from the handled close, not from the request.
  - A scenario whose session script did not complete is reported as FAIL.
- **Still flaky (environment).** Individual scenarios occasionally fail when the bare nested session stalls, or when a title-less full-screen window on all desktops appears in it. Window logs now include `cls`/`wtype`/`allDesk` to identify that window next time.
