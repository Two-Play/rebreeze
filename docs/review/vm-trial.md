# Trial run on a real system in a virtual machine

26 to 28 December 2026. ReBreeze was installed for real, by the documented
path, in a fresh Fedora KDE guest, used, and removed again. This page says
how to repeat it, what worked, what did not, what was fixed on the way and
what is left. Pictures: [`docs/screenshots/vm/`](../screenshots/vm/).

| | |
|---|---|
| Guest | Fedora 45 KDE (live image `Fedora-KDE-45-1.4-x86_64`), Plasma 6.8.4, KWin 6.8.4-3, Qt 6.12.1, KDE Frameworks / Breeze icons 6.33 |
| Machine | QEMU/KVM as the normal user, 4 cores, 4 GB memory, thin 12 GB disk, 1600×900, software rendering (llvmpipe) |
| User | `tester` ("Test User"), test files in `~/trialdata` |
| Host | untouched: nothing installed, no `sudo`, no shared folder; the repository went in as a git bundle |

## Set-up, to repeat it

Everything is in [`tools/vm/`](../../tools/vm/) and lives in
`~/.cache/rebreeze/vm` on the host (8.1 GB after this run).

```bash
tools/vm/vm.sh fetch      # the Fedora KDE live image, checked against Fedora's signed CHECKSUM
tools/vm/vm.sh create     # unattended installation from tools/vm/ks.cfg
tools/vm/vm.sh start      # headless; waits for SSH on 127.0.0.1:2245
tools/vm/vm.sh push       # the current commit into ~/rebreeze of the guest
tools/vm/vm.sh ssh        # a shell in the guest, as tester
tools/vm/vm.sh shot a.png # a picture of the guest's screen
tools/vm/vm.sh stop
```

`vm.sh click|move|wheel|key|type` drive the guest's mouse and keyboard
through QEMU's monitor (`tools/vm/qmp.py`). The image was deleted after the
installation to save space: `create` needs `fetch` (the download) again. The disk of this run is kept; delete `~/.cache/rebreeze/vm` to get
rid of it.

What the guest needed beyond a plain installation:

- **No first-run wizard.** Fedora 45 starts `plasma-setup` on the first
  boot even when the kickstart made a user. `ks.cfg` touches
  `/etc/plasma-setup-done`.
- **Klassy.** `install.sh` stops without it, and Fedora has no `klassy`
  package (see L-3). It came from the openSUSE Build Service repository
  `home:paulmcauley` (`Fedora_45`, klassy 6.7.4), with the user's approval.
- **The toolbox.** `setup.sh` offers to create `rebreeze-dev`
  (`registry.fedoraproject.org/fedora-toolbox:45`); its package list is
  enough for all apps. Glass needs `kwin-devel libepoxy-devel libdrm-devel
  kdecoration-devel` on top, which `glass.sh` says itself.
- **Animations.** KWin on llvmpipe reports every scripted effect as not
  supported, its own too. A drop-in for `plasma-kwin_wayland.service` with
  `KWIN_EFFECTS_FORCE_ANIMATIONS=1` let `rebreeze-osd`, `rebreeze-menus`
  and Glass load. This is a limit of the machine, not of ReBreeze.
- Automatic locking, dimming and suspend were switched off in the guest so
  that it stays reachable; `python3-numpy` was installed for the sounds.

## Results

**pass** worked as intended. **fixed** failed, the cause is fixed on this
branch and the fix was tried in the guest. **finding** works with a flaw
that is listed further down. **not possible** the machine cannot show it.

### 1. Fresh installation and first sign-in

| What | Result | Evidence |
|---|---|---|
| `./install.sh` without Klassy | finding L-3 | stops with "Klassy is not installed", status 1; the hint `sudo dnf install klassy` finds no package on Fedora (picture 02) |
| `./setup.sh`: toolbox, build of the assistant, summary | pass | pictures 03, 06 |
| Assistant, first run: theme, task bar, start menu, tray | pass | |
| Assistant, first run: the 13 app steps | **fixed** | every one "exit code 1" (picture 04): `rebreeze_install` ran `cat` on a file list that does not exist before the first installation, under `set -euo pipefail` (`tools/build.sh`). Second run: all green (picture 07) |
| plasmashell during the panel steps | finding L-6 | one SIGABRT on 26.12. 15:40:49, plasmashell restarted by itself; not seen again in about ten later restarts |
| After signing in again: colour scheme, look-and-feel, Plasma theme, icons, window decoration | pass | `ReBreezeEisblau`, `org.kde.rebreeze.desktop`, `rebreeze`, `ReBreeze`, `org.kde.klassy` |
| Widget style | **fixed** | `kdeglobals` said `ReBreeze`, but `QT_PLUGIN_PATH` named `~/.local/lib64/qt6/plugins`, which does not exist; the plugin is in `~/.local/lib64/plugins` (`widgetstyle.sh` guessed when the CMake cache had no entry). Glass's own environment file names the right folder, which can hide this |
| Start menu, quick settings, date applet, task bar | pass | pictures 08, 09, 10 |
| Place of the task bar on Fedora's panel | finding L-1 | tray, clock and "show desktop" sit directly after the tasks at the left (picture 05) |
| Services after sign-in | pass | `rebreeze-notifications`, the polkit agent, notes, clock, backup watcher, store notifier, task manager watcher and the file picker portal all run |
| Translations of plasmoids and lock screen | finding L-5 | stock Fedora KDE has no `msgfmt`: "Note: msgfmt … missing", they stay English |
| KWin effects | pass | `rebreeze-osd`, `rebreeze-menus`, `rebreezeglass` loaded and supported, KWin's blur off; script `rebreeze-center-launcher` loaded (with the animation switch above) |
| `glass.sh install` | **fixed** | CMake: "Qt6::Widgets target not found" (KWin's link interface names it, `find_package` did not ask for it) |

### 2. Review rows that needed a real system

Fourteen rows went from `[~]` to `[x]`; the notes in `docs/review/*.md`
say how each was checked.

| Row | Result | |
|---|---|---|
| C-11, C-23 Glass scripts against a real KWin | pass | one script per app; after `kill -9` the next app start unloads the stale one |
| U-07 clock, `--background` between two processes | pass | |
| P-10 task bar with less than its preferred width | pass | scrolls, arrow hint (picture 33) |
| P-12 keyboard focus in the quick settings popup | pass | picture 28 |
| P-14 night light through `gdbus` | pass, one **fixed** | the tile's icon `night-light` is not in Breeze; now `redshift-status-on` |
| P-15 settings dialog of a plasmoid, "Apply" | pass | picture 30 |
| P-18 "open settings" from the panel | pass | starts `rebreeze-settings` through the `PATH` prefix |
| P-19, P-20 panel scripts and their backup | pass | see item 3 |
| P-21 which windows the menu effect takes | **fixed** | KWin 6.8 reports the menus of Plasma and of Wayland apps only as `popupWindow`; the narrowed test saw none of them any more |
| P-27 start menu on a low screen | pass | 640×480 (picture 32) |
| P-34 splash screen | pass | picture 29 |
| SU-25 "Check now" with the watcher running | **fixed** | the wheel ran 60 s and ended in "The check did not finish": the page never read the time of the last check again |
| P-11 (menu key), P-24 | not tried | |
| P-13, SU-39, SU-41, SU-44, U-14 | not possible | no Wi-Fi, Bluetooth, printer, second screen or audible sound in the machine |
| S-23, S-30 SDDM theme | not possible | Fedora 45 KDE has no SDDM, see item 5 |
| S-07, S-17 (Flatpak restart, prepared offline update) | not tried | no Flatpak app was installed |

### 3. Tray and panel

| What | Result | Evidence |
|---|---|---|
| Hover and pressed look of start button, quick settings, date applet | pass | rounded highlight, lighter when pressed (picture 15). The bell lives inside Plasma's own tray and only shows a tooltip |
| "Block sleep and screen locking" against PowerDevil | pass | on: `ActiveInhibitions` has `sleep` and `idle` from plasmashell with the applet's reason, `HasInhibition` true (PowerDevil activates them about 5 s after the click); off: empty (picture 14) |
| `datetime.sh disable`, `enable`, `enable` again | pass | status 0 each, the third says there is nothing to do; `…rebreeze-datetime.bak` equals the configuration from before |
| `tray.sh group`, `quick`; `taskbar.sh`, `startmenu.sh` `disable`/`enable` | pass | status 0, one plasmashell afterwards, backup equals the state before |
| Calendar events | pass | holidays from Plasma's calendar plugin show as dots and in the list (picture 31). Appointments need Akonadi, which was not set up |
| Notification popups with real apps | **fixed** | no popup at all: plasmashell asks for `org.freedesktop.Notifications` with "replace" at every start and the service allowed it. Now the service never gives the name away; confirmed after a cold start and about ten plasmashell restarts (pictures 11, 13) |
| Inline reply | pass | typed "yes at noon": signal `NotificationReplied(2, "yes at noon")`, then `NotificationClosed` (picture 12) |
| Notification centre | pass | lists the popups, "Close all" works |
| Night light tile | **fixed** | see P-14 |

### 4. Apps

| What | Result | Evidence |
|---|---|---|
| All 16 apps with a window, from the start menu's search | pass | each started the ReBreeze program and drew its window (picture 16) |
| Open a picture from Files | pass | double click opens Photos (picture 18); `audio/ogg`, `video/webm` → Media Player, folders → Files |
| Text files | finding | open in KWrite: the assistant only makes Photos, Media Player, Files and Terminal default apps, as its text says |
| Quick preview with Space | pass | picture 17 |
| File picker portal with a GTK app | pass | `zenity --file-selection` shows the ReBreeze dialog and gets the chosen path back (picture 21) |
| Polkit agent with a real `pkexec` | pass | prompt with user and details, "The password is not correct" on a wrong one, `uid=0` after the right one (pictures 19, 20) |
| Error and warning notes in all apps | **fixed** | the icon was a plain coloured square: Breeze has no `-symbolic` variants of `dialog-error` and friends, and its coloured ones are a filled square that a mask flattens (`Notice.qml`) |
| Store against PackageKit: search, details | pass | pictures 22, 23. `kcolorchooser` is not found because it has no AppStream entry; one remote screenshot did not decode |
| Store: install one small package | pass | KTimer: one PackageKit transaction, no password asked for the administrator account, `rpm -q ktimer` afterwards (picture 24) |
| Settings: display, sound, network, update | pass | the QEMU screen and its modes, PipeWire's devices, the wired connection, real times of the last check (picture 25) |
| Settings: Bluetooth, printers | not possible | no device |
| Journal while the apps ran | finding L-7 | a `ReferenceError` in the editor, a polish loop in Storage, and warnings |

### 5. Sign-in screen and lock screen

| What | Result | Evidence |
|---|---|---|
| SDDM theme | not possible | Fedora 45 KDE signs in with Plasma Login Manager; there is no `sddm` package and no `/usr/share/sddm` (picture 34). L-2 |
| `./sddm.sh` on such a system | **fixed** | ended with status 2 and not one word; now says that SDDM is missing and changes nothing |
| Lock screen | pass | clock view and password view (pictures 26, 27); a wrong password is said, the right one unlocks |
| Raw text below the password field | **fixed** | "auth=authinfo\_unavail" stood there for good: Fedora's PAM stack for fingerprints says that and ends when there is no reader, and the line was never cleared |
| Log-out dialog | pass | picture 35 |
| `./lockscreen.sh test` in the guest | pass except one | every case passes but "the German texts are used" of the log-out dialog, because the guest has no `msgfmt` (L-5) |

### 6. Removal

"Remove ReBreeze" in the assistant, with "Also remove the apps" (pictures
36 to 38), then signing in again.

| What | Result | Evidence |
|---|---|---|
| Plasma back to stock | pass | `kdeglobals`, `plasmarc` and `ksplashrc` are identical to the copies from before the installation; panel with Fedora's pinned launchers, Breeze, Plasma's notifications and polkit agent |
| System folders | pass | nothing of ReBreeze in `/etc`, `/usr`, `/var/lib` |
| Apps the assistant does not know | finding L-4 | notes, recorder, storage, quick preview, backup, gallery and Glass stay, with two services still running. Their own `uninstall` removes them (status 0 each) |
| Widget style plugin | **fixed** | `rebreeze6.so` stayed (same wrong folder as in item 1) |
| Translations of gallery and notifications | **fixed** | their `.mo` files stayed; the script tests now check every app script |
| Default apps | finding L-4 | `~/.config/mimeapps.list` still names the removed apps for about 80 file types |
| Other leftovers | finding L-4 | see the list there |

## What was fixed

Each with a test in the isolated session where one was possible.

| Commit | What | Test |
|---|---|---|
| `2cf5223` | `tools/build.sh`: the first installation of any app failed under `set -e` | `tools/tests/scripts.sh`, new case |
| `043d0fb` | Glass did not configure against KWin 6.8.4 (`Qt6::Widgets`) | built and loaded in the guest |
| `22567ca` | notifications lost their bus name to plasmashell | `notifications.sh test`, new check |
| `a5abe6f` | `Notice`: error and warning icons were plain squares | seen in the guest |
| `7a46be0` | Settings: "Check now" never noticed the finished check | `tests/updates.qml`, new case |
| `a6b16db` | menu effect saw no menu of a Wayland app | logged in the guest's KWin |
| `3f3c7c8` | quick settings: night light tile without an icon | seen in the guest |
| `3667618`, `239d23a` | lock screen: raw PAM text of a sign-in method that is not there | `lockscreen.sh test`, new check; seen in the guest |
| `5e98f8b` | widget style: wrong plugin folder for Qt, plugin left behind on removal | `tools/tests/scripts.sh`, new case |
| `1be2deb` | gallery, notifications: translation left behind on removal | `tools/tests/scripts.sh`, new check |
| `d731992` | `sddm.sh` silent without SDDM | run in the guest |

Also: `tools/vm/` itself, and `ks.cfg` skipping Fedora's first-run wizard.

## Larger findings, not fixed

They need a decision or more than a small change.

**L-1 Task bar on a stock panel.**
`plasmoid/org.kde.rebreeze.tasks/contents/ui/main.qml` asks for its content
width (`Layout.maximumWidth: fullLength`, no fill). KDE's own task manager
fills the panel, so Fedora's default panel has no spacer: after
`taskbar.sh enable` the tray, the clock and "show desktop" move to the left,
right behind the last task (picture 05). Either the plasmoid gets a "fill
the panel" mode, or `taskbar.sh enable` adds a spacer after it when the
panel has none. Related: the start menu's pinned list starts with KDE's
apps (Dolphin, Konsole, Discover …) although their ReBreeze counterparts
were just installed.

**L-2 No sign-in theme where there is no SDDM.**
Fedora 45 KDE ships Plasma Login Manager. The ReBreeze sign-in screen is an
SDDM theme, so on this system the first screen stays stock. The assistant
and `README.md` do not say so.

**L-3 Klassy.**
`install.sh` (and the assistant's first page) stop without Klassy, and the
hint to install it with `dnf` does not work on Fedora: there is no such
package. The text should name a source that exists, or ReBreeze should run
without Klassy with Breeze's decoration.

**L-4 What the removal leaves.**
- The assistant offers 14 apps. Notes, recorder, storage, quick preview,
  gallery, backup, Glass, the lock screen and the date applet are not
  offered for installation, and "Remove ReBreeze" does not remove the first
  seven of them. After the removal `rebreeze-notes` and
  `rebreeze-backup --watch` still ran, with their timers.
- `~/.config/mimeapps.list`: `tools/default-apps.sh` makes the apps default
  and nothing takes that back. The entries then name launchers that are
  gone (Plasma falls back to another app, so files still open).
- Four panel backups
  `plasma-org.kde.plasma.desktop-appletsrc.rebreeze-{datetime,startmenu,taskbar,tray}.bak`.
- `[ReBreezeState]` in `~/.config/PlasmaDiscoverUpdates`, the Klassy preset
  "ReBreeze" in `~/.config/klassy/windecopresetsrc`, `blurEnabled=true` in
  `kwinrc` (written by `glass.sh disable`; the same as the default), empty
  folders `~/.config/autostart` and `~/.config/environment.d`,
  `~/.local/state/rebreeze-{backup,editor}`.
- Said by the scripts and meant to stay: `*.pre-uninstall` copies of four
  files, the notes, the settings of clock, media player, storage and
  recorder. Not said: `~/.config/rebreeze-filesrc` and
  `rebreeze-taskmanagerrc` stay too.

**L-5 `msgfmt`.**
A stock Fedora KDE has no gettext tools. `install.sh` and `lockscreen.sh`
then leave plasmoids and lock screen in English with a note. The catalogs
could be built in the toolbox like the apps'. The lock screen test should
skip its German check without `msgfmt` instead of failing.

**L-6 One crash of plasmashell.**
SIGABRT while the assistant ran the panel steps of the first installation
(26.12., 15:40:49; the core dump is in the guest's journal). plasmashell
came back by itself and the steps went through. It did not happen again and
was not analysed.

**L-7 Journal of the apps.**
- `rebreeze-editor`: `qrc:/qml/Main.qml:1211: ReferenceError: view is not
  defined` (the "go to line" dialog's label, before a document view exists).
- `rebreeze-storage`: `OverviewPage.qml:141:9: QML Row: possible
  QQuickItem::polish() loop`, five times at start.
- Several apps: "Could not attach Keys property to: FormDialog … is not an
  Item".
- `rebreeze-imageviewer`: "Member rotation … overrides a member of the base
  object".
- Store: "Error decoding" for a remote screenshot; `DelegateModel::cancel:
  index out range` once while searching.

**L-8 Small things seen on the way.**
- The log-out dialog's background was almost black, not the blurred
  desktop. On llvmpipe this may be the machine.
- The panel scripts keep one backup each and overwrite it on the next run.
- `apps/settings/tests/run.sh` goes on with the default test when
  `REBREEZE_TEST_QML` names a file that does not exist (only `realpath`
  complains).
- `settings.sh` has no `test` command, unlike most app scripts.

## Not tried

Bluetooth, printers, Wi-Fi, a second screen, audible sound, the SDDM theme
(no such hardware or software in the machine); Flatpak apps in the store
and the restart of a running Flatpak app; appointments from Akonadi in the
date applet; the menu key in the task bar; a vertical panel; X11.

## Checks on the host

The host was only used for the script tests (stand-in programs, no build)
while the machine ran, and for the tests of the fixes after it was shut
down, one at a time with `REBREEZE_JOBS=3`. After each run
`findmnt /run/user/1000/doc` showed `fuse.portal`.

| Test on the host (Qt 6.12.1, KWin 6.8.4) | Result |
|---|---|
| `tools/tests/scripts.sh` | 53 passed, 0 failed |
| `./notifications.sh test` | 112 passed, 0 failed |
| `./lockscreen.sh test` | all cases passed |
| `plasmoid/tests/panel.sh quicksettings` | 54 passed, 0 failed |
| `apps/settings/tests/run.sh` with `tests/updates.qml` | 40 passed, 0 failed |

In the guest: `./notifications.sh test` 112 passed, `tests/updates.qml` 40
passed, `./lockscreen.sh test` as said under item 5. Glass and the menu
effect were only built and tried in the guest.
