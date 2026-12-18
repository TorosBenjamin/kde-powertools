# super-scroll

- **Super + scroll** switches to the previous/next workspace, anywhere: over
  windows, the desktop or panels.
- **Super + Shift + scroll** does the same and takes the active window along.

No wrap-around at the first/last workspace. One wheel notch is one workspace
(high-resolution wheels send bursts; events within 150 ms count as one).

## Why it exists

KWin's only built-in option, *Window Actions → Modifier key + mouse wheel →
Previous/Next Desktop*, moves the **window under the pointer** to the next
desktop along with you; there is no "just switch" variant. From
`src/window.cpp`:

```cpp
case Options::MousePreviousDesktop:
    workspace()->windowToPreviousDesktop(this);
```

KWin scripts and declarative (QML) effects cannot bind the mouse wheel at all.
Only native effects can, through `EffectsHandler::registerAxisShortcut()`,
which is all this plugin does (`src/superscroll.cpp`, ~80 lines; it never
paints anything).

The catch with native KWin plugins is that they must be built against the
exact KWin they run in. `install.sh` therefore adds a systemd drop-in to
`plasma-kwin_wayland.service` that runs `ensure-built.sh` before KWin starts:
when `libkwin` has changed since the last build, the plugin is rebuilt (a few
seconds, once per KWin update). If the build fails the plugin is removed, so a
KWin update can never leave a broken plugin behind.

`find_package(KWin)` is avoided on purpose: its CMake config requires the
Vulkan headers, which this plugin does not use. The library and headers are
located directly instead.

## Install

```sh
./install.sh      # then log out and back in once
./uninstall.sh
```

Requires a C++ compiler, `cmake`, `extra-cmake-modules` and the KWin headers
(shipped in the `kwin` package on Arch/CachyOS). Tested with KWin 6.8.4.
