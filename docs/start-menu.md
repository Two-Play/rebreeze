# Start menu

[← back to the README](../README.md)

A start menu with search, pinned apps and recent files (`plasmoid/org.kde.rebreeze.startmenu`).
It uses Plasma's own launcher models, so there is nothing to compile.

- **Search** on top: apps, settings, files, calculator and more through KRunner,
  with the actions of the chosen result next to the list.
- **Pinned** apps, reordered by drag or Ctrl+Shift+Left/Right.
- **Recommended**: recently used files.
- **All apps** by name, with a letter grid to jump.
- **Footer**: account settings, lock, switch user, log out and the power options.

```bash
./startmenu.sh enable     # replaces the KDE launcher in the panel
./startmenu.sh disable    # Kickoff again
```

`plasmoid/tests/startmenu.sh [folder for screenshots]` loads the menu in a
throw-away session and checks the pages, the search and pinning.
