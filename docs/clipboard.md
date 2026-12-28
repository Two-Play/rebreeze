# Clipboard history and emoji picker

Two small popups at the pointer, in the ReBreeze glass look: the clipboard
history on **Meta+V** and an emoji picker on **Meta+.** One program,
`rebreeze-clipboard` (`apps/clipboard`), shows both.

<p>
  <img src="screenshots/clipboard.png" width="49%" alt="Clipboard history">
  <img src="screenshots/emoji.png" width="49%" alt="Emoji picker">
</p>

```bash
./clipboard.sh install        # build and install; changes nothing else
./clipboard.sh enable         # Meta+V and Meta+. open the popups, the widget joins the tray
./clipboard.sh paste on       # optional: paste the chosen entry at once (see below)
./clipboard.sh status         # who has the shortcuts, whether pasting is on
./clipboard.sh disable        # both shortcuts back to their former owners
./clipboard.sh test           # the tests, in a throw-away session
```

## What it builds on

**The history is Klipper's.** Plasma keeps it inside `plasmashell` (the
`HistoryModel` of `libklipper`, stored in `~/.local/share/klipper`). ReBreeze
does not keep a second one and no ReBreeze process watches the clipboard:

- Loading Klipper's QML model (`org.kde.plasma.private.clipboard`) in a
  program of our own would make that program a second recorder: the model
  starts listening to the clipboard as soon as it exists. Not done.
- Klipper's D-Bus interface (`org.kde.klipper.klipper`) only knows text: no
  pictures, no pinning, no deleting of one entry.
- So a widget without a face, `plasmoid/org.kde.rebreeze.clipboard`, sits in
  the system tray (status "hidden", it never shows) and uses Klipper's own
  model where it already lives, inside Plasma. It hands the entries to the
  popup over the session bus **only while the popup is open**, and only to
  `rebreeze-clipboard`; the popup drops the list when it closes. Choosing,
  pinning (Klipper's stars) and deleting go back the same way and are done
  by Klipper.

Without the widget (`./clipboard.sh run`, or before `enable`) the popup falls
back to Klipper's D-Bus interface: text entries only, and it says so.

Entries a password manager marks as secret (`x-kde-passwordManagerHint`) are
never in the list: Klipper does not store them, and the popup stores nothing
at all. Text is shown as plain text, long entries shortened. Pictures are in
the history only if Klipper is set to keep them (its setting "ignore images"
off).

**The emoji** come from Plasma's own emoji selector (`plasma-desktop`,
`/usr/share/plasma/emoji/<language>.dict`, built from Unicode CLDR): names in
the desktop's language, search in German and English, the nine Unicode
categories, skin tones, recently used. Two more tabs, symbols and kaomoji,
are short lists of our own. Nothing is downloaded.

## Keys

| | |
|---|---|
| type | search |
| arrows, Page up/down | move |
| Enter or click | choose (copy, and paste if turned on) |
| Shift+Enter | history: as plain text |
| Ctrl+P | history: pin or unpin (pinned entries stay on top and survive "clear all") |
| Delete | history: delete the entry |
| Escape, click outside, the shortcut again | close |

"Clear all" asks first and leaves pinned entries.

## Pasting on Wayland: what works and what does not

- **Copying always works.** The chosen entry (or emoji) is put on the
  clipboard; a line in the popup says "Copied. Paste it with Ctrl+V."
- **Pasting into the window that had the focus is off by default** and has
  to be turned on with `./clipboard.sh paste on`. On Wayland a program cannot
  put text into another program's window. The only way is to press the paste
  key for the user: KWin's `org_kde_kwin_fake_input` protocol. Turned on, the
  popup closes, waits until the clipboard has the entry and the window has
  its focus back, and presses **Shift+Insert** (`PasteKeys=ctrl-v` in
  `~/.config/rebreeze-clipboardrc` presses Ctrl+V instead). It presses
  nothing else, and nothing at all while the switch is off: the part of the
  program that can press keys is then not even created.
- KWin 6.8 hands this protocol to any program that asks, with or without the
  `X-KDE-Wayland-Interfaces` line in its desktop file (tested in a nested
  KWin). The switch is therefore the program's own; `paste on` still writes
  that line, for compositors that do check it.
- The popup cannot know whether the paste arrived, or whether the focused
  window takes Shift+Insert (a few programs paste the mouse selection with
  it; use `PasteKeys=ctrl-v` there, which terminals in turn do not take).
- **The text cursor of another window cannot be found** on Wayland, so the
  popup opens at the pointer, kept inside the screen.
- On X11 nothing is pasted: the popup copies.

## Shortcuts

`./clipboard.sh enable` asks KGlobalAccel who has Meta+V and Meta+. (in a
stock Plasma: Klipper's "show at pointer" and the emoji selector), writes
those owners to `~/.local/share/rebreeze/backup/clipboard-shortcuts.json`,
takes the keys from them and gives them to the popups. Only then does the
installed desktop file name the two shortcuts. `disable` gives each key back
to its former owner (unless something else has taken it meanwhile) and
removes the backup. `uninstall.sh` does the same.

## Tests

`./clipboard.sh test` (or `apps/clipboard/tests/run.sh`, `shortcuts.sh`) runs
everything in a throw-away session: a nested `kwin_wayland --virtual`, a
private D-Bus session, private configuration, data and runtime folders. The
clipboard there is the nested KWin's, with test entries; the real clipboard,
its history and the real shortcuts are never read or changed.

- with the widget (in `plasmawindowed`, with Klipper's real model) and
  pasting on: list, order, thumbnail, files, a secret copy that must not
  appear, search, pin, delete, clear all with its question, choosing by key
  and by click, the paste arriving in a test window, plain-text paste, the
  emoji picker (German and English search, skin tones, recents, symbols,
  kaomoji), the card at the pointer, closing
- the same with pasting off, light scheme: nothing is pressed, the notice shows
- without the widget, German: the text-only fallback against a stand-in for
  Klipper's D-Bus interface
- shortcuts against the nested KWin's real KGlobalAccel: another program
  holds Meta+V; enable, backup, pressing the keys starts the popups, disable

## Not tested in a real session

The tests cannot stand in for: the widget inside the real system tray, the
real owners of the shortcuts (Klipper, the emoji selector), Klipper's D-Bus
fallback against the real Klipper, the blur behind the card, pasting into
real programs (terminals, browsers, Flatpak apps), and several screens.
