# kde-powertools

Small, self-contained fixes and utilities for KDE Plasma 6 on Wayland.

Each tool lives in its own directory under `tools/`, installs into `$HOME`
without root, and can be removed cleanly. Nothing is shared between them beyond
this layout, so you can install just the one you need.

## Tools

| Tool | What it fixes |
|---|---|
| [`display-switcher`](tools/display-switcher) | The display-layout chooser (Fn+F7 / Meta+P) silently does nothing when more than two displays are connected. Adds sharp mirroring, a remembered primary monitor, and a hotplug guard. |
| [`gnome-overview`](tools/gnome-overview) | Plasma's Overview darkens the background (hard-coded). A GNOME-style overview on Super: blurred wallpaper, workspace strip, side-by-side workspaces with drag-and-drop, type-to-search. |
| [`dynamic-workspaces`](tools/dynamic-workspaces) | KWin has a fixed number of desktops. GNOME-style dynamic workspaces: always one empty at the end, empty ones disappear. Optional Super+1..9 bindings. |
| [`super-scroll`](tools/super-scroll) | KWin's modifier+wheel option drags the window along. Super+scroll switches workspace; Super+Shift+scroll takes the active window with you. |

## Install

Each tool has its own installer:

```sh
git clone https://github.com/TorosBenjamin/kde-powertools
cd kde-powertools/tools/display-switcher
./install.sh
```

See the tool's own README for requirements and usage.

## Why these exist

The last three together give Plasma a GNOME-like workspace workflow while
keeping KDE's apps.

These started as fixes for a real setup — a Lenovo Yoga on CachyOS, driving two
monitors through a USB-C KVM — where several things that work fine with a
single external monitor break with two. Where a problem turned out to be an
upstream limitation, the tool's README quotes the relevant upstream source so
you can judge for yourself rather than taking it on faith.

## Contributing

Issues and pull requests welcome. If you are adding a tool, keep it in the same
shape: a directory under `tools/`, a user-level `install.sh` and
`uninstall.sh`, and a README that explains the underlying problem.

## Licence

GPL-2.0-or-later. See [LICENSE](LICENSE).
