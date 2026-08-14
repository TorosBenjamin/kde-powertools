# display-switcher

A working display-layout chooser for **Plasma 6 on Wayland** when you have
**more than two displays** — a laptop panel plus a dock or KVM with two
monitors, for example.

On such a setup, pressing the display key (Fn+F7 on most laptops, or Meta+P)
brings up KDE's "Switch Display" OSD, you pick an option, and **nothing
happens**. No error, no log entry, no D-Bus traffic. This replaces that chooser
with one that works, and adds a few things the stock one does not do.

![layouts: external / internal / mirror / extend left / extend right](https://img.shields.io/badge/layouts-5-blue)

## Why the stock OSD does nothing

This is an upstream limitation, not a misconfiguration. From kscreen's
[`common/osdaction.cpp`](https://invent.kde.org/plasma/kscreen/-/blob/master/common/osdaction.cpp),
at the top of `applyAction()`:

```cpp
if (outputs.size() != 2) {
    return nullptr;
}
```

The OSD handles **exactly two** outputs — one internal panel and one external,
which it finds as "the output that is not the internal one". With three
connected outputs `applyAction()` returns `nullptr`, `OsdManager` connects its
completion handler to a null job, and the selection is silently dropped.

Two things follow, both of which shape this tool:

- **The OSD cannot be driven from outside.** Its D-Bus interface
  ([`org.kde.kscreen.osdService.xml`](https://invent.kde.org/plasma/kscreen/-/blob/master/osd/org.kde.kscreen.osdService.xml))
  declares two methods, `showActionSelector` and `hideOsd`, and **no signals**.
  The selection never leaves the process. So the chooser here is a
  reimplementation, modelled on upstream's `OsdSelector.qml`, using the same
  Plasma components and Breeze OSD icons.
- **The `kscreen` KDED module is a red herring.** It ships
  `X-KDE-OnlyShowOnQtPlatforms=cxcb`, so it never loads on Wayland — but the
  OSD applies layouts in-process, so that module is not in the path at all.

## What it does

* **Five layouts** — externals only, panel only, mirror, and extend with the
  panel on either side. Works with any number of outputs, not just two.
* **Mirroring that stays sharp.** Cloning normally scales the source
  framebuffer into each replica's mode, so a 1920x1200 panel mirrored onto
  1920x1080 monitors is downscaled *and* aspect-squashed. This picks the
  highest resolution all outputs share, sets everyone to it, and sources from
  an external — so the monitors are pixel-for-pixel. Native resolutions are
  restored when you leave mirror mode.
* **Remembers your primary monitor**, keyed on the output's **UUID**, not its
  connector name. Names are not stable: re-enumerating an MST chain (switching
  a KVM, replugging a dock) renamed `DP-7`/`DP-8` to `DP-9`/`DP-10` for the
  same two monitors. It also picks up a primary set in System Settings instead
  of clobbering it.
* **Keeps refresh rates.** It only changes a mode when the resolution is wrong,
  and takes the *resolution* from `preferredModes` rather than the whole mode —
  the EDID-preferred mode of a 144Hz monitor is often 1920x1080@60, so
  "restore preferred" would quietly cost you 84Hz.
* **Never blacks you out.** A layout that would leave zero outputs enabled is
  replaced by a sensible one — "panel only" on a desktop with no panel, or any
  external layout while a KVM is switched away.
* **Hotplug guard** — an optional user service that re-enables a display if a
  disconnect ever leaves none enabled.

## Requirements

Plasma 6, Wayland, `kscreen-doctor`, Python 3.9+, and `qml6` with the Plasma
QML components (`org.kde.plasma.components`, `org.kde.ksvg`, `org.kde.kirigami`).
Breeze icons supply the OSD artwork. If `qml6` is missing it falls back to
`kdialog`.

## Install

```sh
git clone https://github.com/TorosBenjamin/kde-powertools
cd kde-powertools/tools/display-switcher
./install.sh
```

Everything lands under `$HOME`; no root required. Then **log out and back in**
— see the note below.

Uninstall with `./uninstall.sh`.

## Usage

```
display-layout --menu             # the chooser — this is what Fn+F7 runs
display-layout --list             # connected outputs, uuids, current layout
display-layout external           # external monitors only
display-layout internal           # laptop panel only
display-layout clone              # mirror at a shared resolution
display-layout extend-left        # extend, panel right of the monitors
display-layout extend-right       # extend, panel left of the monitors
display-layout cycle              # step through the common three
display-layout --set-primary DP-2 # set and remember the primary (name or uuid)
```

In the chooser: arrow keys move, Enter applies, Escape cancels, hover previews.

## The one gotcha: log out after installing

`kglobalaccel` resolves a Service shortcut's desktop file **and its `Exec`
line** once, at login. Editing or moving that file changes nothing in a running
session, and you will see errors like:

```
Could not find the program '/home/you/.local/bin/display-cycle.py'
Unable to make the service Display Configuration executable, aborting execution.
```

Both mean the running `kglobalaccel` is still pointing at whatever the file
said when you logged in. Log out and back in and it picks up the new target.
Everything except the key binding works immediately.

Related: the shortcut file is installed to `~/.local/share/kglobalaccel/`,
which is not a standard applications directory, so KIO requires it to be
**executable** before it will launch it. `install.sh` sets that bit.

## How the shortcut is wired

The installer writes `~/.local/share/kglobalaccel/org.kde.kscreen.desktop`,
shadowing the system file of the same name. It keeps the same component and
action names so the `Display` binding already stored in `kglobalshortcutsrc`
keeps matching — only `Exec` changes. Delete that file to return to stock.

## Limitations

* Plasma 6 / Wayland only. On X11 the stock OSD works via the KDED module.
* Mirroring with mixed aspect ratios still resamples *somewhere* — the tool
  makes the monitors native and lets the odd-sized panel take the scaling.
* The hotplug guard polls sysfs every 2s rather than subscribing to udev,
  because `udevadm monitor --udev` could not be shown to deliver events
  reliably without root. Verify it with `display-hotplug-guard --check`.

## Upstream

The two-output assumption is worth fixing upstream; anyone with a dock or KVM
and two monitors hits it. If you file or find a bug report, link it here.
