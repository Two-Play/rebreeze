# Quick preview

[← back to the README](../README.md)

`apps/quicklook` (`rebreeze-quicklook`) shows a file without starting its
app: select it in Files, press **Space**, and a window opens with the
file in it. Space or Esc close it again.

```bash
./quicklook.sh run ~/Pictures/photo.jpg              # one file
./quicklook.sh run a.pdf --list a.pdf b.png c.txt    # the arrow keys go through the list
./quicklook.sh install                               # to ~/.local, with "Preview" in Dolphin
./quicklook.sh uninstall
./quicklook.sh test [folder for screenshots]
```

## What it shows

| Kind | Preview |
|---|---|
| Pictures | fitted into the window; animated GIF and WebP play, SVG is drawn sharp at every size. Zoom with Ctrl and the wheel, by pinching, with + − 0 or the buttons that appear on hover; a double click switches between fitted and the real size |
| Video and music | plays at once (QtMultimedia), with play/pause, a bar to jump, the time and sound on/off; music shows its cover (where KIO finds one), title and artist |
| PDF | the pages one below the other, fitted to the width; Page Up/Down turn pages, a chip says "Page 2 of 5" |
| Text and code | the first 512 KiB in a fixed font with line numbers, coloured by its language (KDE's syntax highlighting, as in Kate) |
| Markdown | rendered: headings, lists, emphasis, code, tables, quotes; pictures in the document are not loaded, only web and mail links open |
| Archives | zip, tar.*, 7z, ar: the folders and files inside with their sizes, read through KIO's archive workers (nothing is unpacked) |
| Fonts | the name, the alphabet and figures, a sample sentence in seven sizes |
| 3D models | glTF/GLB, OBJ, STL, PLY, FBX … read like in the 3D viewer, lit and slowly turning; drag to turn, wheel to zoom |
| Folders | how many things are in it, and – once counted – how many files and folders and how large |
| Anything else | a large thumbnail where KIO's thumbnailers make one (documents, e-books, …), else its icon, with type, size, dates and where it is |

A file that turns out to be something else (a text file with binary
content, a broken PDF or video) shows the facts instead. So does a kind
whose QML module is missing: the previewers for video and music
(`qt6-qtmultimedia`), PDF (`qt6-qtpdf`), code colours
(`kf6-syntax-highlighting`, else plain text) and 3D models
(`qt6-qtquick3d`) need them only at run time, the build needs none of
their headers.

## The window

- The header shows the file's icon and name, its type, size and what the
  previewer found ("1920 × 1080", "12 pages", "3 files, 1 folder · 2 MB
  unpacked"), and "3 of 12" when there are several.
- **Open with \<app\>** (Enter) opens it in the app that opens this type
  and closes the preview; without one, KIO asks which app to use. In a
  narrow window the button shows only the app's icon.
- **Copy** (Ctrl+C) puts the file on the clipboard, to paste it in Files.
  **Show in its folder** opens the folder with the file selected.
  **Full screen** (F or F11, or a double click on the header).
- ← → (and ↑ ↓) go to the previous and next file.
- The size follows the content – a large picture fills most of the screen,
  a PDF takes the shape of its first page – and a small KWin script keeps
  it in the middle of the screen whenever the size changes (on Wayland an
  app cannot place its own window). It opens with a short zoom and is
  see-through like the other ReBreeze apps when the glass setting is on.

## Files and Dolphin

In **Files**, Space shows the selected file, with the other files of the
folder for the arrow keys; with several files selected, it goes through
those. Moving the selection while the preview is open shows the new file,
and the preview's arrow keys select the file in Files. Space does nothing
special while a name is being typed (type-ahead) or renamed.

`./quicklook.sh install` also puts **Preview** into Dolphin's context menu
(a service menu in `~/.local/share/kio/servicemenus`); `uninstall` takes
it away.

## How it works

One process serves every preview: the first start registers
`org.kde.rebreeze.quicklook` on the session bus, a second start (or Files)
hands its files over (`/QuickLook`, `org.kde.rebreeze.QuickLook`:
`show`, `toggle`, `update`, `hide`, `isShown`, the signals `shownChanged`
and `fileChanged`) and the window is reused. Hidden for five minutes, the
process quits.

```bash
dbus-send --session --print-reply --dest=org.kde.rebreeze.quicklook /QuickLook \
    org.kde.rebreeze.QuickLook.show array:string:"file:///tmp/a.png" int32:0 string:""
```

## Tests

The tests use the **test build** (`~/.cache/rebreeze/quicklook-test-build`, built
by `./quicklook.sh test`): only it reads the test switches (`REBREEZE_QUICKLOOK_TEST`, …,
see `apps/common/src/testhooks.h`); the installed program ignores them and
does not contain their names. `tests/run.sh` refuses a build without them.

`./quicklook.sh test` runs `apps/quicklook/tests/run.sh` three times (dark,
light, German) in a throw-away session (nested KWin, private bus and
folders). `tests/make-files.sh` makes the test files: pictures (also
animated and SVG), a two-page PDF, a zip and a tar.gz, code, Markdown, a
font copied from the system, an OBJ cube, a folder, unknown data, and a
video and a piece of music with ffmpeg (from the toolbox, else the host's;
without ffmpeg these are left out with a note). The test goes through
them with the arrow keys and checks the previewer and what it shows for
each, zoom, pages, the header's buttons, full screen, the size and place
of the window, Space and Esc, and a second start reusing the window.
Space in Files is checked by the Files test (`apps/files/tests/run.sh`).
