# Files

[← back to the README](../README.md)

![Files](screenshots/files.png)

`apps/files` is a file manager in the look of the settings app, with tabs,
a command bar and a details pane. Still in progress. It is built on KIO,
Dolphin's own file layer, so everything Dolphin can open works here too: the
trash, network places (sftp, smb …), devices that are mounted on click, the
search through all subfolders and the recently used files. Copying, moving and
deleting show their progress in the notifications and on the taskbar,
conflicts get KDE's usual dialogs, and the Ctrl+Z undo is shared with Dolphin.

- **Tabs** on top (Ctrl+T, Ctrl+W, middle click closes), the active tab
  grows out of the raised band below. Started without
  a folder, the window opens the way it was last closed: tabs, split views,
  size (View › Reopen tabs on start, on by default).
- **Own title bar** (View menu): the tabs move into the window's top edge
  and KDE's title bar goes away, at once; rounded corners as set in
  Settings (such a window has no shadow).
- **Address bar** with the path as clickable parts, starting at the place
  it lies in (Home, Documents, a drive); the arrow after a part lists its
  subfolders. A click on the free space (or Ctrl+L) lets you type a path.
- **Search**: typing filters the folder, Enter searches all subfolders.
- **Command bar**: New (folder, text document – named in place right
  away), cut, copy, paste, rename, delete, sorting, view, and "…" for
  undo, selection, pin to Quick access, terminal and properties.
- **Three views**: details (sortable, resizable columns), tiles and icons
  in four sizes with previews of pictures, videos and documents (the same
  thumbnailers and cache as Dolphin). Ctrl+1/2/3, Ctrl+plus/minus.
- **Selection**: click, Ctrl+click, Shift+click, a
  rectangle on the free space, arrow keys, typing the first letters of a
  name; optional check boxes. F2 or a slow second click renames in place.
- **Drag and drop** between folders, places, the address bar and other
  apps (Ctrl copies, Shift moves, otherwise moved on the same drive and
  copied to another one).
- **Start page** with Quick access, the drives with how full they are and
  the recently used files; on the left KDE's places, grouped into Quick
  access, drives and network, with eject buttons.
- **Details pane** (Alt+P) with a large preview and the facts of a file.
- Hidden items (Ctrl+H), file name extensions, single or double click as
  set in KDE.
- **File operations** ("…" menu): the last copies, moves and deletions, and
  after a cancel, an error or skipped conflicts which files were done and
  which were not.
- While dragging, a label says what letting go does ("Move to …", "Copy to …").
- A typed path that does not exist, or a name that is taken, is reported
  and stays there to be corrected.

- **Split view** (Ctrl+Shift+S, or the View menu): two folders side by side
  in one tab, to move files between them. The places on the left, the
  details pane and the shortcuts work on the side in use (marked with a
  line; a click or F6 changes it). Drag files across, or use "Copy/Move to
  the other side" in the context menu. The line between the sides can be
  dragged.
- **Renaming many files** (select several, F2): number them or replace text
  in the names. Every new name is shown first, with what stands in the way
  (taken, twice, empty); nothing happens until all of them work. Extensions
  stay, names may be swapped or moved on by a number, and one Undo takes it
  all back.

## File picker

"Open file…" and "Save as…" of apps that ask the desktop portal (Firefox,
Chromium, Flatpak apps …) can come from Files: the same address bar, places and
views, with a bar for the name, the file type and the app's own choices.
Installing changes nothing yet; it is switched on and off separately, and KDE's
dialog stays as the fallback.

```bash
./files.sh picker on       # use the picker of Files
./files.sh picker off      # KDE's dialog again
./files.sh picker status
```

`apps/files/tests/picker.sh [binary] [folder for screenshots]` calls the picker
as the portal does, in a throw-away session, and checks the answers.

## Build

```bash
./files.sh install     # build in the toolbox and install to ~/.local
./files.sh run         # build, install to ~/.local (the portal needs the .desktop file there) and start
./files.sh uninstall
```

`apps/files/tests/run.sh [binary of the test build] [folder for screenshots]`
(default `~/.cache/rebreeze/files-test-build/rebreeze-files`, see README.md) opens the
window in a throw-away session on a test folder and checks the list
(sorting, hidden files, filter, selection, keyboard, new folder and
renaming, copy and undo, views, tabs, search).
