# ReBreeze

A modern, neutral dark look for **KDE Plasma 6** – calm, rounded and translucent – plus
own apps in the same style. Based on Breeze and
[Klassy](https://github.com/paulmcauley/klassy): neutral charcoal instead of
blue-grey, rounded corners, blur behind panels and popups, clearly graded contrast.

<p align="center">
  <img src="docs/screenshots/files.png" width="49%" alt="File manager">
  <img src="docs/screenshots/store.png" width="49%" alt="Store">
  <img src="docs/screenshots/settings.png" width="49%" alt="Settings app">
  <img src="docs/screenshots/taskmanager.png" width="49%" alt="Task manager">
</p>

## What's inside

| | |
|---|---|
| **Colours** | dark and light, four accents: Eisblau (ice blue), Platin, Petrol, Bernstein |
| **Window frames** | Klassy decoration, full-height buttons, 12 px radius, translucent title bar |
| **Controls** | Klassy style, 5 px radius, flat buttons, translucent menus, slim scroll bars |
| **Panel & popups** | floating, acrylic blur, flyout header and footer |
| **Animations** | menus roll out, volume OSD glides, busy dots, centred start menu |
| **Sounds** | three synthesised sound themes: `glas`, `tiefe`, `aura` |

Every part and where it lives: [docs/theme.md](docs/theme.md).

## Install

Needs Plasma 6 and Klassy (`klassy-settings`). For the sounds also
`python3-numpy` and `ffmpeg`. No sudo.

The easiest way is the [setup assistant](docs/installer.md): a window that
looks at your system, lets you pick colours, accent, sounds, panel widgets
and apps, sets up default apps and runs everything with a progress view.

```bash
./setup.sh                      # the setup assistant (also: change, update, remove)
```

Or by hand, without building anything:

```bash
./install.sh                    # dark, Eisblau accent (ice blue)
./install.sh --light            # the light colour scheme
./install.sh --accent Petrol    # Eisblau | Platin | Petrol | Bernstein
./install.sh --sound aura       # glas | tiefe | aura
./install.sh --layout           # centred panel – REPLACES all panels!
./uninstall.sh                  # restore the backup
```

The first run backs up the touched configuration to `~/.local/share/rebreeze/backup`.

## Optional extras

| | Script | |
|---|---|---|
| [Animated taskbar](docs/taskbar.md) | `./taskbar.sh enable` | gliding active pill, live window previews, jump lists, progress and badges |
| [Quick settings](docs/quick-settings.md) | `./tray.sh quick` | one tray button for Wi-Fi, Bluetooth, volume, brightness, power … |
| [Start menu](docs/start-menu.md) | `./startmenu.sh enable` | start menu: search, pinned apps, all apps, recent files, power |
| [Date and time](docs/datetime.md) | `./datetime.sh enable` | the clock in the panel: time and date, a month calendar with the day's events and week numbers, links to the calendar and the clock app |
| [Clipboard and emoji](docs/clipboard.md) | `./clipboard.sh enable` | clipboard history on Meta+V (Klipper's own history: text, pictures, files, pinning, search) and an emoji picker on Meta+., two popups at the pointer |
| [Icon theme](docs/icons.md) | `./icons.sh install` | **ReBreeze Fluent**: outline symbols, accent folders, file types, app tiles |
| [Sign-in screen](docs/sign-in.md) | `./sddm.sh` | lock view with clock and weather, then sign-in; `--test` to preview first |
| [Lock screen](docs/lock-screen.md) | `./lockscreen.sh enable` | Plasma's lock screen and log-out dialog in the look of the sign-in screen; `test` to try it without locking |

Each script can undo itself (`disable`, `reset`, `uninstall`, `--remove`).

## Apps

Own apps in C++/QML, sharing one UI library (`apps/common`, `ReBreezeUi`:
built once, installed with the first app and removed with the last, see
[apps/common/README.md](apps/common/README.md)).
They are built in a Fedora toolbox (setup at the top of each script) and
installed per user to `~/.local`, e.g. `./files.sh install`. All of them share
one text field style and one glass switch (Mica: the blurred wallpaper
behind the window).

| App | |
|---|---|
| [Settings](docs/settings-app.md) | replaces System Settings, clearly laid out – every KDE module has its own page |
| [Files](docs/files.md) | file manager on KIO: tabs, breadcrumbs, three views, previews, details pane |
| [Task manager](docs/taskmanager.md) | processes grouped by app, live graphs for CPU, memory, disks, network, GPU and NPU, battery, temperatures and fans |
| [Store](docs/store.md) | Fedora packages and Flatpaks: categories, search, app pages, updates with a tray notifier |
| UI Gallery (`./gallery.sh run`) | every building block of `ReBreeze.Ui` and `ReBreeze.Style`, live, with its code and a search; shown in any colour scheme |
| Notifications (`./notifications.sh install`) | the notification popups in the ReBreeze look, stacked bottom right as toasts, with actions, a reply field, pictures and progress; its own bell in the tray opens a notification centre with the missed ones grouped by app, do not disturb, quiet hours and muted apps; replaces Plasma's popups and bell ([docs](docs/notifications.md)) |
| [ReBreeze Glass](docs/glass-effect.md) (`./glass.sh install`, optional) | the blur as a KWin effect of our own: windows stay glass in the overview and the window switcher instead of turning see-through, and the glass keeps its dark or light colour over anything (text contrast measured, at least 4.5:1); has to be built again after a KWin update |
| [Window management](docs/windows.md) (`./windows.sh enable`, optional) | snap layouts (Meta+Z, a bar at the top edge while dragging, snap assist for the remaining areas), the window switcher in the ReBreeze look, Meta+Tab for the overview and shortcuts to make and close virtual desktops; plain KWin scripts, every changed setting is given back by `./windows.sh disable` |
| Dialog style (`./widgetstyle.sh install`) | a Qt widget style over Breeze (or your current one): KDE input and password dialogs get 24 px margins, a footer band and an accent-filled default button |
| Password prompt (`./polkitagent.sh install`) | the administrator password prompt (polkit) as a ReBreeze dialog, in place of KDE's |
| [Terminal](docs/terminal.md) | tabs, several shells, find, colour schemes, own emulation without extra packages |
| [Media player](docs/mediaplayer.md) | music and videos: library with albums and artists, play queue, full-screen video, Plasma media controls (MPRIS) |
| Photos (`./imageviewer.sh install`) | image viewer: film strip of the folder, zoom, turning, slide show, EXIF info pane |
| [Calculator](docs/calculator.md) | calculator: Standard, Scientific, Programmer (HEX/DEC/OCT/BIN, bit operations), date calculation, 11 unit converters, history and memory, exact decimal arithmetic |
| [3D Viewer](docs/modelviewer.md) | 3D models (glTF/GLB, OBJ, STL, PLY, FBX) to turn around and light: preset views, studio/outdoor/neutral light, wireframe, normals and UV check, animations, info pane, pictures of the view |
| [Editor](docs/editor.md) | text and code editor with tabs: highlighting for hundreds of languages, find and replace with regular expressions, find in files, encodings and line endings, column selection, folding, the tabs of last time |
| [Clock](docs/clock.md) | alarms with repeat days, snooze and their own window when they ring (also with the window closed, `./clock.sh install`), several named timers with a mini window, a stopwatch with laps in hundredths, a world clock with day and night, focus sessions with a daily goal |
| [Calendar](docs/calendar.md) | events in a month, week, day and agenda view: made with a double click or a drag over a time range, moved and resized with the mouse or the keyboard, repeating events (change one, the following or all), reminders (also with the window closed, `./calendar.sh install`), several calendars with colours, holidays, search and undo; one iCalendar file per calendar, no account needed, import, export and read-only calendars from an address; its events show in the panel's date popup |
| [Backup](docs/backup.md) | backs up the home folder to a USB drive, a folder or a network share with restic (encrypted on request, the password in KWallet) or rsync, every hour, day or week or when the drive is plugged in (`./backup.sh install`), keeps hourly, daily, weekly and monthly backups, restores files and older versions from a timeline, and shows the system's Btrfs snapshots with a warning before they fill the disk |
| [Voice recorder](docs/recorder.md) | voice recordings from a chosen microphone with a live waveform, pause and markers, also with the window closed (tray); Opus, FLAC, WAV or MP3; a list with search, playback at 0.5–2× with ±10 s, trimming and cutting, offline transcripts when whisper.cpp is installed |
| [Notes](docs/notes.md) | sticky notes on the desktop: each its own window in a soft colour, with check lists, links and pictures; an overview with search, colour filter, archive and recently deleted; one Markdown file per note (`./notes.sh install` brings them back at sign-in) |
| [Storage](docs/storage.md) | what takes space on each disk (apps, system, Btrfs snapshots, documents, caches, …) and the largest files and folders; a safe clean-up of 15 categories that asks first (snapshots of the timeline, caches, Trash, old kernels, logs, Flatpak and container leftovers, duplicates, …), administrator steps through polkit; an hourly automatic clean-up and a low-space warning (`./storage.sh install`) |
| [Quick preview](docs/quicklook.md) | Space in Files shows the selected file without starting its app: pictures (also animated), video and music, PDFs, code in colour, Markdown, archives, fonts, 3D models, folders, and the facts of anything else; the arrow keys go to the next file; "Preview" in Dolphin with `./quicklook.sh install` |

The terminal (`./terminal.sh install`) has tabs that
grow out of the terminal below, a menu for the other shells, copy and paste
with Ctrl+Shift+C/V, a find bar, zoom with Ctrl+Plus/Minus and a settings tab
for shell, font, colour scheme and cursor. Its terminal emulation is its own,
on `forkpty()`, so it needs no extra packages.

The media player (`./mediaplayer.sh install`) builds its library from the
music and video folders, plays with QtMultimedia and shows up in Plasma's
media controls; files open from the command line, by drag and drop or with
*Open with*.

**Photos** (`./imageviewer.sh install`, program `rebreeze-imageviewer`) opens a
picture from the command line, a drop or the file dialog and goes through
the other pictures of its folder with the arrow keys or the film strip.
Zoom with the wheel, Ctrl +/− or by dragging, fit or show at 100 %, turn
in steps of 90° (only the view, the file stays as it is), full screen
(F11) and a slide show (F5). The info pane (Ctrl+I) shows size,
resolution, dates and – with KFileMetaData – the camera's EXIF facts.
Delete moves the picture to the trash after asking; the right-click menu
offers “Open with” and “Show in folder”.

Settings, Files and Store are still in progress. Each app has
`apps/<app>/tests/run.sh`, which drives the UI in a throw-away session – the real
desktop is not touched.

The tests use a build of their own, the **test build**
(`~/.cache/rebreeze/<app>-test-build`, CMake option `-DREBREEZE_TEST_HOOKS=ON`;
`tools/build.sh`: `rebreeze_test_build_dir`, `rebreeze_test_build`). Only it
obeys the test switches (`REBREEZE_<APP>_TEST` loads a test QML file,
`REBREEZE_TASKMANAGER_ELEVATE` replaces the elevation helper, …); in the
normal build, which `run` and `install` use, they are compiled out
(`apps/common/src/testhooks.h`). `./<app>.sh test` builds and uses the test
build, `tests/run.sh` takes it by default and refuses a program without the
switches (`<program> --has-test-hooks` exits 0 only in a test build), and
installing refuses a test build. The shared library has no test switches: both
builds of an app use the same build of it (`~/.cache/rebreeze/ui-build`,
built by `tools/build.sh` before the app; nothing is installed for that).
