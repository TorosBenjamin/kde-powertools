# gnome-overview

A GNOME-style overview for KWin 6. Press **Super**.

- The background is the wallpaper, **blurred but not darkened**.
- A strip of live workspace thumbnails sits at the top; click one to switch.
  It is optional: *System Settings → Desktop Effects → GNOME-style Overview →
  configure*, "Show workspace thumbnails at the top".
- Each workspace is a rounded card showing its own wallpaper, side by side in a
  row. The neighbouring workspaces peek in from the screen edges. Switching
  (←/→, mouse wheel, clicking a thumbnail or neighbour) scrolls the row.
- Drag a window onto a neighbouring workspace or a thumbnail to move it there.
- **Super+A** opens the overview on an app grid: every application A–Z in
  pages (scroll or ←/→ to page, click or Enter to launch). Super+A again or Esc
  closes it; Super switches to the workspaces.
  Sleep, Log Out, Restart and Shut Down are at the bottom right.
- Search shows matching apps as large icons first, then results from other
  sources (files, settings, windows…) in cards. Arrow keys move the
  highlight, Enter runs it.
- Just start typing to search (KRunner/Milou results). Enter runs the top hit.
- Opening and closing animate every window between its real position and its
  place in the grid, and the panel fades back in on close.

Works well together with [`dynamic-workspaces`](../dynamic-workspaces) and
[`super-scroll`](../super-scroll).

## Why it exists

Plasma's own Overview effect darkens the background, and the dimming is
hard-coded in QML that is compiled into `libkwin`, so it cannot be themed or
configured away. This is a separate declarative effect (`X-Plasma-API:
declarativescript`) built on the same private building blocks KWin's Overview
uses (`WindowHeap`, `WindowHeapDelegate` from `org.kde.kwin.private.effects`).

A few KWin behaviours this effect has to work around, for the curious:

- **Opening right after a workspace switch.** `QuickSceneEffect::startInternal()`
  silently returns while another full-screen effect is active, and the Slide
  effect is one until its spring settles to within 1 px (about 0.7 s after
  Super+1). The effect counts its views and retries until KWin actually creates
  them, so a Super press during the slide opens the overview when it ends
  instead of being lost.
- **Window positions.** `WindowHeapDelegate` measures a window's "natural"
  position relative to the heap and offsets the window image by the cell's own
  position; both are overridden so closing lands pixel-exactly on the real
  window.
- **Stacking.** KWin applies stacking order to the image inside each cell, not
  to the cells, so overlapping (e.g. maximized) windows would draw in creation
  order. Cells get `z: window.stackingOrder`.

## Install

```sh
./install.sh      # then log out and back in once
./uninstall.sh    # removes it and gives Super back to the launcher
```

Requires Plasma 6 (tested on 6.8.4), `milou` for search and Plasma's kicker
module (part of plasma-workspace) for the app grid.

If Plasma's Application Dashboard widget owns Meta+A, the effect's default
binding is refused. Remove the widget or its shortcut, then set
"Toggle GNOME-style App Grid" to Meta+A in System Settings → Shortcuts → KWin.

## Tests

`test/govtest.sh` runs the effect in a throwaway nested `kwin_wayland` with its
own config directory (your real config is copied, never modified), opens
Konsole and Dolphin in it, drives the overview over D-Bus and checks per-frame
window geometry the effect logs when `[Effect-gnomeoverview] DebugLog=true`:

```
$ test/govtest.sh            # all scenarios; or: stack | switch | doubletap | afterswitch | nostrip
=== scenario: switch
  PASS  close: lands on real geometry  -- worst 'Home — Dolphin' off by 0.0px
  PASS  open: smooth, no overshoot
  PASS  stacking order matches real order
  PASS  switch: windows slide sideways, no jumps
  ...
```

`SLOW=n` slows animations for more samples; `SHOTS=1` also saves a screenshot.
Note the script (re)installs the effect package from this checkout first.
Input (typing, dragging) can't be injected into the nested session, so search
and drag-and-drop are not covered.

Note for development: KWin caches effect QML per session, so changes are only
picked up in your real session after a re-login; use the nested test instead.
