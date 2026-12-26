# Notes

[← back to the README](../README.md)

![Notes](screenshots/notes.png)

`apps/notes` (`rebreeze-notes`) puts sticky notes on the desktop. Each note
is a small window of its own; an overview lists them all. It needs no
Akonadi: every note is a Markdown file.

- **Notes on the desktop**: a frameless window in one of eight soft colours
  (yellow, orange, pink, purple, blue, teal, green, grey; each has a light
  and a dark shade that follows the colour scheme). Size and place are
  remembered. The bar on top drags the note; a double click on it rolls the
  note up to its title. The bar has **+** (a new note beside this one),
  **keep on top**, a menu (colour, undo/redo, always on top, roll up, pin,
  export, archive, overview, delete) and **×**, which closes the note
  without deleting it. Notes are kept off the task bar and the pager.
- **Text**: bold, italic, underline, strike-out, bullet, numbered and check
  lists (the boxes can be clicked; Ctrl+Return ticks the current one) and
  links (a click opens them; the pointer turns into a hand over them).
  `- `, `* `, `1. ` and `[] ` at the start of a line make a list; Tab and
  Shift+Tab nest it; Return on an empty item ends it. Pictures can be pasted
  or dropped in (also files from the file manager), pasted web pages are
  cleaned up, a pasted web address becomes a link. Undo and redo.
- **Keys**: Ctrl+B / I / U, Ctrl+Shift+X (strike out), Ctrl+Shift+L (list),
  Ctrl+Shift+O (numbered), Ctrl+Shift+T (check list), Ctrl+K (link),
  Ctrl+Z / Ctrl+Y, Ctrl+N (new note), Ctrl+W (close), Ctrl+Shift+F (the
  overview).
- **Overview**: cards in the notes' colours with title, a few lines, the
  check list's progress ("1/3") and whether the note is on the desktop.
  Search (all words), a colour filter, tabs for **Notes**, **Archive** and
  **Recently deleted**. A click brings the note forward (and back onto the
  desktop). Pinned notes come first, then the most recently changed. **Show
  all** and **Hide all** put every note on the desktop or take them off.
  Archived notes leave the desktop and wait in the archive.
- **Deleting**: a deleted note goes to **Recently deleted** for 30 days
  (with **Undo** right after deleting), can be restored from there, and is
  then removed for good with its pictures.
- **Export and import**: a single note as a Markdown file (its pictures in a
  folder beside it); Markdown, text and HTML files can be imported. If KNotes
  left notes behind (`~/.local/share/notes`), the
  overview's menu offers to import them once.
- **Settings**: the colour of new notes, the text size, the optional global
  shortcut Meta+Alt+N for a new note, whether the notes come back at sign-in,
  and the notes folder.

## The files

`~/.local/share/rebreeze-notes/` holds one file per note,
`note-<date>-<time>-<random>.md`, Markdown with front matter:

```markdown
---
color: blue
x: 200
y: 150
width: 320
height: 330
open: true
created: 2026-12-22T18:06:08+01:00
modified: 2026-12-22T18:06:14+01:00
---
**Shopping**

- [ ] *milk*
- [x] ~~bread~~
- [ ] <u>eggs</u>

See [example.org](https://example.org)

![picture](images/note-20261222-180608-a3ee-38664da1.png)
```

`pinned`, `archived`, `collapsed` and `on-top` appear when they are true;
keys of other programs are kept. Pictures live in `images/`, deleted notes
in `.trash/` (with `deleted:`). Saving waits 0.4 s after the last change and
replaces the file in one step. Changes made by other programs or a sync
folder are picked up while the app runs. The settings are in
`~/.config/rebreeze-notesrc`. `REBREEZE_NOTES_DIR` points the app at another
folder.

## In the background

The notes should be there after sign-in, without the overview.

- `./notes.sh install` installs the app to `~/.local` and the systemd user
  unit `rebreeze-notes.service` (`rebreeze-notes --background`, for
  `graphical-session.target`). Closing the overview then leaves the notes
  running.
- A second start only asks the running one (D-Bus,
  `org.kde.rebreeze.notes`) to show the overview; `--new` (also the desktop
  file's action and the global shortcut) starts a new note.
- Without the unit, the app quits when the overview and the last note are
  closed.
- `./notes.sh uninstall` removes the unit, the app and the shortcut; the
  notes stay.

On Wayland a window cannot place itself. A small KWin script, loaded while
the app runs, moves each note to its place, keeps it off the task bar and
above other windows if asked, and reports where the user moved it. The
windows find each other by a short-lived title (`rbnote:<id>:<x>:<y>:…`).

## Tests

The tests use the **test build** (`~/.cache/rebreeze/notes-test-build`, built
by `./notes.sh test`): only it reads the test switches (`REBREEZE_NOTES_TEST`, …,
see `apps/common/src/testhooks.h`); the installed program ignores them and
does not contain their names. `tests/run.sh` refuses a build without them.

```bash
./notes.sh test [folder for screenshots]
```

- `tests/notestest.cpp` (unit test, a temporary home): the Markdown round
  trip (formats, nesting, lists, check lists, links, pictures, escapes,
  empty lines, Unicode), front matter, create – edit – restart, search and
  the colour filter, delete and restore, the 30 days, an outside edit of a
  file being picked up, export and import, the import of fake KNotes data.
- `tests/windows.qml` drives the app in a throw-away session (nested KWin,
  private D-Bus, private data, configuration and runtime folders) with real
  key presses and clicks: typing, the format keys and buttons, check list
  boxes, a link click, pasting a picture, colour, size and place (through
  KWin), keep on top, roll up, three windows at once, search, filter,
  delete and restore, the settings and the global shortcut. A second run
  of the app checks that everything comes back. It runs in dark, light and
  German.

What only the real desktop shows: the start at sign-in, the global shortcut
(KGlobalAccel reads it at the next sign-in) and dragging with the mouse.
