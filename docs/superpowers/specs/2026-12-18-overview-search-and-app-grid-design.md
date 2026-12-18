# gnome-overview: GNOME-style search and app grid

Date: 2026-12-18. Status: approved design, not implemented.

## Goal

Replace the two remaining non-GNOME parts of the workflow:

1. **Search.** Typing in the overview currently shows Milou's stock
   `ResultsView`, a single list. It should look like GNOME's search: matching
   apps as large icons first, other results grouped by source below.
2. **App grid.** Super+A currently opens Plasma's Application Dashboard widget,
   a separate black full-screen grid. It should be a mode of the overview
   itself: same blurred background, same search field, alphabetical pages.

## Decisions (from the user)

- Search look: GNOME-style (app icon row plus grouped result cards).
- App grid: inside the overview, not a separate window.
- Grid order: A–Z, split into horizontal pages.

## Data sources

Both come from Plasma's existing QML modules, so the effect stays pure QML:

- **Search:** `KRunner::ResultsModel` from `org.kde.milou`. Provides
  `queryString` and `limit`, results grouped by category (runner), with
  display text, subtext, icon and a run action. Already loads in KWin's QML
  engine (the current search uses it).
- **Apps:** `AppsModel` from `org.kde.plasma.private.kicker`, configured as a
  flat, alphabetically sorted list of all applications, with
  `trigger(row, "", null)` to launch.

Risk: kicker is private Plasma API and may assume it runs inside a plasmoid.
**Step 1 of the implementation is a spike** that loads `AppsModel` in the
nested test KWin and logs its row count. If it does not work standalone, the
fallback is a small native app model (KService) in the existing C++ plugin.
`ResultsModel` cannot replace it: its "services" runner only matches by name
and cannot list every app.

## Modes

The overview gets a `mode` property on the effect: `"workspaces" | "search" |
"apps"`.

| Event | From | To |
|---|---|---|
| Super | closed | workspaces |
| Super+A (new shortcut `GnomeOverviewApps`) | closed | apps |
| Super+A | workspaces | apps |
| Super+A | apps | closes |
| Super | any open mode | closes |
| typing a printable character | workspaces / apps | search (remembers origin) |
| search text cleared | search | origin mode |
| Esc | search | origin mode (text cleared) |
| Esc | workspaces / apps | closes |
| launching an app or result | any | closes |

What stays shared: blurred background, search field (always at the top), panel
fade. What changes per mode:

- **workspaces:** as today (strip, cards, window grids).
- **search / apps:** workspace cards and the strip fade out. (Scaling them
  down as well was dropped: scaling a page that contains KWin's `WindowHeap`
  froze KWin.) Window grids keep their layout and only fade, so closing from these
  modes still animates windows back to their real positions correctly.

Super+A moves off the Application Dashboard: the installer binds `Meta+A` to
`GnomeOverviewApps` (as the effect's default `sequence`, like bare Meta) and the
README tells users to remove the dashboard widget's own Meta+A binding.

## Components

New files in `effect/gnomeoverview/contents/ui/`. Each owns one view and talks
to `ScreenView` only through properties and signals:

- **`SearchView.qml`.** Input: `query` (string). Output: `activated()` signal.
  - **App row:** apps matching the query as 96 px icons with names, up to 6,
    centred. The first one is highlighted.
  - **Grouped results:** one translucent rounded card per remaining category
    (Files, Settings, Calculator…). Each card has a header and up to 5 rows
    (icon, text, subtext).
  - **Keyboard:** arrows move a single highlight through the app row and the
    rows in order; Enter runs the highlighted item. `ScreenView` forwards keys
    from the search field via `navigate(key)` and `runCurrent()`.
- **`AppGrid.qml`.** Inputs: none. Output: `activated()`.
  - **Layout:** all apps A–Z as icon plus name, in a `columns × rows` grid sized
    from the available area. Cells are about 9 grid units square.
  - **Pages:** one page per screenful, laid out horizontally. Wheel and ←/→
    change pages, animated (OutCubic, `effect.animationDuration`). Page dots
    sit at the bottom.
  - **Launching:** click launches. Arrows move a highlight and Enter launches.
    Hover and highlight use the same translucent rounded plate as windows.
- **`ScreenView.qml`:** hosts the mode switch and visibility. The old Milou
  `ResultsView` card is removed.

## Look

Everything uses the existing visual language:
- translucent `Kirigami.Theme.backgroundColor` cards;
- `cornerRadius * 3` corners;
- `textColor` at 18% for hover and highlight plates;
- no borders.

Text sits on the blurred wallpaper directly, so names get a subtle shadow for
contrast.

## Testing

The nested-KWin harness (`test/govtest.sh` + `check.py`) gets:

- A debug-only D-Bus-free input hook. When `DebugLog=true`, the effect reads
  `[Effect-gnomeoverview] DebugQuery` and `DebugMode` from its configuration on
  activation, because typing cannot be injected into the nested session.
- **Scenario `apps`:** open in apps mode. Checks:
  - the number of app cells across all pages equals `AppsModel.count`, and is
    greater than 0;
  - no two cells on a page overlap;
  - pages are exactly one page-width apart;
  - every cell is within the screen when its page is current.
- **Scenario `search`:** open with query `konsole`. Checks: the app row is
  non-empty and its first entry is Konsole; at least one other category card
  exists or the app row covers all results; cards do not overlap.
- **Scenario `modes`:** run the mode transitions in the table above through
  the debug hook. Check the logged `mode` sequence, and that closing from
  search and apps modes still lands windows on their real geometry (the
  existing close check, run in those modes).

Every new check is validated by mutation (temporarily breaking the property it
guards and confirming it fails), as with the existing checks.

## Out of scope

App folders, drag-to-reorder, dragging apps onto workspaces, favourites,
right-click menus.
