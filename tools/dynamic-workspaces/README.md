# dynamic-workspaces

GNOME-style workspaces for KWin 6: you never create or delete workspaces by hand.

- There is always exactly one empty workspace at the end. Put a window on it
  and a new empty one appears after it.
- An empty workspace disappears as soon as you leave it.
- Workspaces are renamed "Desktop 1..N" so names always match positions.

Pairs with [`gnome-overview`](../gnome-overview) (Super) and
[`super-scroll`](../super-scroll) (Super+scroll).

## Why it exists

KWin only has a fixed number of virtual desktops. Plasma has no dynamic mode.
This is a small KWin script (`contents/code/main.js`) that watches windows
and desktops and adds or removes desktops to keep the invariant above.

**Session restore:** for the first 30 s after login it only *adds* desktops,
never removes them. Restored apps appear one at a time, so otherwise a
workspace could be removed before its windows came back, and everything ended
up on the same workspace.

## Install

```sh
./install.sh               # active immediately, no re-login
./install.sh --gnome-keys  # also: Super+1..9 switch, Super+Shift+1..9 move the window
./uninstall.sh
```

`--gnome-keys` takes Super+1..9 away from the task manager ("Activate Task
Manager Entry N"), which is where Plasma binds them by default.
