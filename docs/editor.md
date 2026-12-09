# Editor

[← back to the README](../README.md)

`apps/editor` (`rebreeze-editor`) is a text and code editor with tabs in the
look of the other ReBreeze apps. A second start hands its files to the
running window (D-Bus `org.kde.rebreeze.editor`), so *Open with*, the
command line and a drop all end up as tabs of one window;
`rebreeze-editor --new-instance` opens a window of its own.

- **Tabs**: new (Ctrl+N), open (Ctrl+O), save (Ctrl+S), save as, save all
  (Ctrl+Alt+S), close (Ctrl+W), close the others, reopen a closed tab
  (Ctrl+Shift+T). A dot on the tab and an italic title mark unsaved
  changes; closing such a tab asks first. Drag tabs to reorder; with many
  tabs the strip scrolls sideways. Files and folders can be dropped on the
  window; `rebreeze-editor --line 42 file` jumps to a line.
- **Session**: the tabs of last time come back on the next start – also new
  documents that were never saved, with their text, and unsaved edits of
  files (kept every 20 seconds, so a crash loses little). Without it the
  editor asks before quitting with unsaved changes.
- **Highlighting** with KSyntaxHighlighting (KF6): the language comes from
  the file name, the MIME type or the first line (`#!` lines, XML/HTML);
  the language button in the status bar chooses another one, grouped by
  section. The colours follow the ReBreeze scheme (Breeze dark or light).
  Files larger than 2 MB (changeable) are shown without colours, so they
  stay fast; a notice says so.
- **Editing**: line numbers, the current line highlighted, matching
  brackets (Ctrl+B jumps), auto-indent (one step more after `{`, `(`, `[`
  or `:`), tabs or spaces with a chosen width, word wrap (Alt+Z), zoom
  (Ctrl+Plus/Minus/0 or Ctrl with the wheel), spaces and tabs shown as dots
  and arrows, line ends shown. Lines: duplicate (Ctrl+D), delete
  (Ctrl+Shift+L), move (Ctrl+Shift+Up/Down), join (Ctrl+J), sort (A–Z,
  Z–A, ignoring case, by number), remove duplicates, remove trailing
  spaces, indent and unindent, tabs ↔ spaces. Comment or uncomment
  (Ctrl+/) with the language's own marks; upper, lower, title and swapped
  case. Column selection with Alt+drag or Alt+Shift+arrows: typing writes
  into every line. Folding by indentation with arrows beside the line
  numbers (Ctrl+Shift+[, fold all, unfold all).
- **Find and replace** (Ctrl+F, Ctrl+H): match case, whole words, regular
  expressions (`$1` or `\1` in the replacement), only in the selection,
  the number of matches, replace all as one undo step, mark all (the
  marks stay while editing). F3 / Shift+F3 find again, Ctrl+F3 finds the
  selected word. **Go to line** (Ctrl+G) also takes `line:column`.
- **Find in files** (Ctrl+Shift+F): a folder and its subfolders, with file
  filters (`*.cpp *.h`), the same options and a list of results grouped by
  file; a click opens the file with the match selected. It runs in the
  background, skips hidden folders and binary files and stops at 20,000
  matches.
- **Encodings and line endings**: UTF-8, UTF-8 with BOM, UTF-16 LE/BE and
  Latin-1 are recognised (BOM, a check for valid UTF-8, zero bytes for
  UTF-16 without BOM), LF, CRLF and CR as well as mixed ones. Both are in
  the status bar; its menus convert (the next save writes the new form) or
  reopen the file in another encoding. Characters that Latin-1 cannot hold
  are not silently lost: the conversion is refused. Saving is atomic.
- **Changes by other programs**: a notice offers to reload the file or keep
  the own version; a deleted file can be saved again.
- **Binary files** are refused with a message instead of showing garbage.
- **Side panel** (F9): a folder as workspace with its tree (a click opens
  the file, folders can be searched), and the list of open documents.
- **Status bar**: line and column, the selection, the number of lines, zoom,
  insert/overwrite, line endings, encoding and language.
- **Settings** (Ctrl+, or the ⌄ menu, opened as a tab): font (fixed-width
  fonts) and size, tab width, spaces or tabs, auto-indent, wrapping,
  spaces and line ends, line numbers, the current line, folding marks, the
  encoding and line endings of new documents, the highlighting limit,
  restoring the session and **Tabs in the title bar** – the editor's own
  title bar with rounded corners instead of the system's, switched at once,
  like in Files and Terminal.

## Why its own editor view

A QML `TextEdit` lays out and highlights the whole document; with
KSyntaxHighlighting attached it stalled on a 500 KB file. The editor view
(`src/editorview.cpp`) is a `QQuickPaintedItem` over a `QTextDocument` that
draws only the lines in view, with its own document layout
(`src/linelayout.cpp`: equal line height, lines laid out when first shown,
hidden blocks for folding). The highlighter is KSyntaxHighlighting's QML
element, attached to that same document (the headers of the C++ library are
not needed). A 5 MB file opens in about a quarter of a second, and typing
at its end takes a millisecond.

```bash
./editor.sh run           # build in the toolbox and start it
./editor.sh install       # install to ~/.local
./editor.sh uninstall
./editor.sh test [shots]  # build and run the tests in a throw-away session
```

The tests (`apps/editor/tests/run.sh`) run in a throw-away session – a
nested KWin, a private D-Bus and private configuration, data and runtime
folders – with made-up files (`tests/makefiles.py`: a small project in
several languages, each encoding, CRLF, a 5 MB file, a binary file).
`editortest` checks the core: encodings and round trips, line operations,
find and replace, find in files, folding, column editing, changes on disk.
`pages.qml` drives the window and saves a screenshot of each step.
`REBREEZE_TEST_SCHEME=light` and `REBREEZE_TEST_LANGUAGE=de` give the light
scheme and the German translation.
