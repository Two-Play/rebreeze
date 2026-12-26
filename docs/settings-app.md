# Settings app

[← back to the README](../README.md)

![Settings](screenshots/settings.png)

`apps/settings` is an own settings app in the ReBreeze look (C++/QML),
structured in clear areas: System, Bluetooth & devices,
Network & internet, Personalization, Apps, Accounts, Time & language,
Desktop & windows, Accessibility, Privacy & security and Update on the
left, search on top, pages as calm cards on the right. Still in progress.

## Pages

The important settings have own pages that apply changes at once:

- **System**: display (resolution, refresh rate, scale, orientation, HDR,
  adaptive sync; risky changes are undone after 15 s unless kept), sound
  (devices, volume with a live level, volume per app), notifications, power
  (power mode, screen off, sleep, power button), night light, multitasking
  (snapping, Alt+Tab, virtual desktops), remote desktop, background services,
  sign in and out, folders, about (hardware, versions, rename the PC)
- **Devices**: Bluetooth, mouse and touchpad, keyboard (layouts, key repeat),
  game controllers (battery, live test), printers (state, default printer,
  queue, test page), removable media
- **Personalization**: background (wallpapers, fit, lock screen), themes
  (colour scheme, icons, pointer and global theme as previews, Plasma style;
  application style, GTK theme and window frame with a picture of every
  choice), light or dark mode, the glass switch for all ReBreeze apps (Mica:
  the blurred wallpaper behind the window, never the windows behind), rounded
  or square corners (windows, panel, start menu and popups), controls of the
  ReBreeze apps in their own design or from the application style, fonts,
  lock screen, system sounds, start screen, desktop effects
- **Apps**: default apps, autostart, file types, app permissions, web search
  keywords, window rules, legacy X11 apps, rendering
- **Accounts, time & language**: your account, sign in and out, date & time,
  language & region (display language, formats, spell checking), day and
  night, password wallet
- **Desktop & windows**: general behaviour (single click, animation speed,
  touch mode), window behaviour (focus, title bar, placement, snapping),
  screen edges, keyboard shortcuts, window scripts, activities
- **Network**: Wi-Fi, connections, airplane mode, proxy, hotspot, mobile network
- **Accessibility, privacy, update**: zoom, colour filters, sticky/slow/bounce
  keys, pointer size, on-screen keyboard; search, file search, activity history,
  feedback (the levels beside what each one sends, with the data
  of the last real report); updates: automatic updates (system packages
  and Flatpaks apart), how often and at what time, download only or also
  install, system updates right away, at the next restart or asked each
  time, metered connections, pausing for 1, 2 or 4 weeks, notifications
  (or only for security updates), the state (last check, last install,
  a restart or log-out that is due, an update waiting for the restart)
  and the history from dnf or PackageKit. The keys are Discover's where it
  has them (see `apps/store/src/updatepolicy.h`); the updating itself is
  done by the store's tray watcher through PackageKit, nothing needs root.
  `REBREEZE_TEST_ISOLATED=1 REBREEZE_TEST_PACKAGEKIT=1
  REBREEZE_TEST_QML=tests/updates.qml tests/run.sh` tests the page against
  a made-up PackageKit and dnf

The style and frame pictures are drawn by a hidden second process of the app,
so a plugin that crashes only costs its picture. The GTK theme also reaches
GTK 4 apps and, if wanted, Flatpak apps.

All pages use the same configuration and services as the KDE modules. The app
follows the colour scheme, so it fits Breeze Light as well as dark schemes,
and the mouse wheel only scrolls the page: drop-down lists, number fields and
sliders change with the wheel only after they were clicked.

No KDE settings module is embedded or started: every setting the KDE modules
offer has its own page here, built from the shared ReBreeze.Ui cards. A KDE
module name given at the start (`rebreeze-settings kcm_mouse`) or found by the
search opens the own page that replaces it. Pages live in `qml/` and helpers
in `src/`; both are picked up by the build without being listed, and a helper
registers itself for QML with `REBREEZE_SINGLETON` (`src/registry.h`).

## Building

It is built in a toolbox with the same Fedora release (the commands are at the
top of `settings.sh`) and installed per user:

```bash
./settings.sh install     # build and install to ~/.local
./settings.sh run         # build and start from the build folder
./settings.sh uninstall
```

## Tests

`apps/settings/tests/run.sh` (with the test build,
`~/.cache/rebreeze/settings-test-build/rebreeze-settings`, see README.md)
drives the own pages (switches, lists, buttons)
and checks that each change arrives where KDE keeps it. It runs in a
throw-away session – a nested KWin with a virtual screen, its own D-Bus and a
copy of the configuration – so the real desktop is not touched. Power mode,
network, Bluetooth, time zone and device name talk to the real system
services: for them it only checks that the pages show what the system
reports, without changing anything.
`REBREEZE_TEST_QML=apps/settings/tests/system.qml apps/settings/tests/run.sh`
switches the power mode and Bluetooth for real and puts both back right away
(automatic time is left out: it asks for the administrator password).

Whether every setting of KDE's own modules can be reached is checked in a
fully cut-off session (its own system bus, every call recorded, programs that
change the system replaced): `tests/walk.qml` works every control of every
page, `tests/targeted.qml` the settings that need a choice first (a driver, a
device, a second screen, …). Stand-ins replace KWin's input devices
(`REBREEZE_TEST_INPUT=1`), BlueZ and `/dev/rfkill` (`REBREEZE_TEST_BLUEZ=1`).
`tests/walk-compare.py` then lists each KDE setting (from the modules'
schemas, and optionally from a JSON list of the properties their interfaces
set) as reached or not:

```bash
cd apps/settings
REBREEZE_TEST_ISOLATED=1 REBREEZE_TEST_INPUT=1 REBREEZE_TEST_BLUEZ=1 REBREEZE_TEST_OUT=/tmp/walk REBREEZE_TEST_QML=tests/walk.qml REBREEZE_TEST_TIMEOUT=3600 tests/run.sh
REBREEZE_TEST_ISOLATED=1 REBREEZE_TEST_INPUT=1 REBREEZE_TEST_BLUEZ=1 REBREEZE_TEST_OUT=/tmp/targeted REBREEZE_TEST_QML=tests/targeted.qml REBREEZE_TEST_TIMEOUT=600 tests/run.sh
python3 tests/walk-compare.py /tmp/walk,/tmp/targeted
```
