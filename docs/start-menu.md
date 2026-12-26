# Start menu

[← back to the README](../README.md)

A start menu with search, pinned apps and recent files (`plasmoid/org.kde.rebreeze.startmenu`).
It uses Plasma's own launcher models, so there is nothing to compile.

- **Search** on top: one field for apps, settings, files, calculations and
  more (see below).
- **Pinned** apps, reordered by drag or Ctrl+Shift+Left/Right.
- **Recommended**: recently used files.
- **All apps** by name, with a letter grid to jump.
- **Footer**: account settings, lock, switch user, log out and the power options.

```bash
./startmenu.sh enable     # replaces the KDE launcher in the panel
./startmenu.sh disable    # Kickoff again
```

## Search

<img src="screenshots/startmenu-search.png" width="60%" alt="Search results in the start menu">

Typing anywhere in the open menu searches. The results come from KRunner's
plugins, through the model Kickoff uses (`org.kde.plasma.private.kicker`,
`RunnerModel`), one model per kind of result:

| Group | Found by |
|---|---|
| Apps | installed applications (`krunner_services`) |
| Settings | the pages of the ReBreeze settings app when it is installed (by title, description and search words, in the language of the desktop or in English); else KDE's settings modules (`krunner_systemsettings`) |
| Documents | indexed files (Baloo), recently used files, places and paths |
| Calculator | calculations and unit conversions (`2+3`, `10 km in miles`) |
| Web | web search keywords (`gg: …`) and bookmarks, as far as they are switched on in KRunner |
| System | power and session actions, windows |
| Command line | a word that is a program; always last |

- The **best match** is on top; a title that fits the text best wins, ReBreeze's
  own apps and settings pages count a little more.
- **Chips** (All, Apps, Documents, Settings) show one kind only.
- The **right pane** shows the selected result large with its actions: open,
  run as administrator (apps; through `kdesu`, else `pkexec`), pin to Start,
  pin to the task bar (with the ReBreeze task bar in the same panel), open the
  location, and what the result offers itself (jump list entries, copy …).
- Plugins answer one after another. The list is built once, a moment after
  typing stops; what comes later is added at the end of its group, so the best
  match and the order of the results stay. While plugins still search, a thin
  line moves under the chips.
- Which kinds are searched is set in the menu's settings (right-click the
  start button → Configure). A plugin switched off in Plasma's own search
  settings stays off here too.

| Key | |
|---|---|
| Up / Down | choose a result |
| Enter | open it |
| Ctrl+Enter | open its location (apps, documents) |
| Tab | to the actions of the result (Up, Down, Enter; Left or Escape lead back) |
| Shift+Tab | to the chips (Left, Right) |
| Menu key | the actions as a menu |
| Escape | clear the search; once more closes the menu |

The list of settings pages (`contents/ui/SettingsPages.qml`) and its German
texts are generated from the settings app: after changing
`apps/settings/qml/Nav.qml` run `tools/sync-settings-pages.py` (the test fails
when it is out of date).

## Test

`plasmoid/tests/startmenu.sh [folder for screenshots]` loads the menu in a
throw-away session and checks the pages, pinning and the search: with the real
KRunner plugins on test apps and test documents (a private file index), and
with stand-ins for the sources where the order of their answers matters.
