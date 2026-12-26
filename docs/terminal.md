# Terminal

[← back to the README](../README.md)

![Terminal](screenshots/terminal.png)

`apps/terminal` (`rebreeze-terminal`) is a terminal with tabs in the look of
the other ReBreeze apps, the active tab grows
out of the terminal below it and has its colour, **+** opens a tab with the
default shell, the **⌄** beside it one with another shell from `/etc/shells`
or the settings.

- **Shell**: a new tab starts the system's default shell for the user – the
  login shell of the passwd entry, else `$SHELL`, else `/bin/sh`. A shell
  chosen in the settings wins; the shells of `/etc/shells` stay in the ⌄
  menu and the settings, the default marked "(default)".
- **Tabs**: drag to reorder, middle click closes, right click duplicates or
  closes the others. A tab closes when its shell ends (with an error it stays
  and shows the exit code until Enter). Closing a tab where a program still
  runs, or a window with several tabs, asks first.
- **Copy and paste**: Ctrl+Shift+C / Ctrl+Shift+V, Shift+Insert, the right
  click menu; select by dragging, a double click selects a word, a triple
  click the line; middle click pastes the selection. Pasting is bracketed,
  so the shell does not run pasted lines on its own.
- **Find** (Ctrl+Shift+F): the matches in the screen and the scrollback,
  Enter goes up, Shift+Enter down.
- **Font size**: Ctrl+Plus / Ctrl+Minus / Ctrl+0 or Ctrl with the wheel.
- **Settings** (Ctrl+, or the ⌄ menu, opened as a tab): the shell, font
  (only fixed-width fonts) and size, colour scheme with a preview (*Like the
  window*, ReBreeze dark/light, Breeze, Solarized dark/light), cursor shape
  and blinking, background opacity for see-through windows, scrollback
  length, copy on select, asking before closing. The controls are the
  library's (`Glass::applyControlStyle()`: ReBreeze.Style, or KDE's own if
  chosen for all ReBreeze apps).
- **Title bar**: *Tabs in the title bar* in the settings switches between the
  system's title bar and the app's own (client-side, like Files): tabs in
  the title bar, wide flat window buttons, rounded corners, drag the free
  space to move, double click to maximize. It applies at once.
- `rebreeze-terminal --workdir <folder>` starts in a folder,
  `rebreeze-terminal -e <command> [args]` runs a command instead of the shell.

The terminal emulation is the app's own (`src/emulator.cpp`, an
xterm-256color subset: cursor and scroll regions, 16/256/24-bit colours, the
alternate screen, mouse reporting, bracketed paste, OSC titles and working
folder) on `forkpty()` from the C library, so it needs no terminal library –
neither the toolbox nor the host needs an extra package. Box-drawing and
block characters are drawn by the app so frames have no gaps.

```bash
./terminal.sh run         # build in the toolbox and start it
./terminal.sh install     # install to ~/.local
./terminal.sh uninstall
apps/terminal/tests/run.sh ~/.cache/rebreeze/terminal-test-build/rebreeze-terminal [shots]   # the test build (README.md)
```

The test runs in a throw-away session with a test home (prompt
`test@rebreeze`) and a test user: `fakepasswd.so` from the build folder
(LD_PRELOAD) gives the app a passwd entry with the login shell `/bin/fish`,
so the default shell is tried without the real user. Glass is on, with a
test wallpaper for Mica. `REBREEZE_TEST_SCHEME=light`,
`REBREEZE_TEST_LANGUAGE=de` and `REBREEZE_TEST_GLASS=off` switch scheme,
language and glass. The emulation
itself has a unit test (`ctest --test-dir ~/.cache/rebreeze/terminal-build`).
