# Store

[← back to the README](../README.md)

![Store](screenshots/store.png)

`apps/store` finds, installs and updates apps, like Discover but in the
look of the settings app and the file manager. Still in progress. It reads the
AppStream catalogues the system already has (Fedora and RPM Fusion packages,
Flathub and the other Flatpak remotes), merges them by app and keeps the
result in `~/.cache/rebreeze-store` so later starts are quick.

- **Start page** with an app of the day, popular apps, the categories as
  tiles and the newest releases.
- **Categories and search** in the sidebar, plus "All apps"; results as
  cards with the source (Fedora, Flathub …), finer categories as chips
  (Photography, Emulators …), filters for the source and installed apps,
  ordered by name or newest release, in pages of 60.
- **App page** with screenshots (click for full size), size, permissions,
  age rating, licence and languages at a glance; the description, what is
  new and the version history, the permissions in plain words (read from
  the Flatpak's metadata; packages are marked as not sandboxed), links
  (website, help, report a problem, donate, source code …) and all facts.
  When an app comes from several sources you choose which one to install.
- **Installed** lists the apps on this computer with their source, a
  filter, Open and Remove (asks first).
- **Updates** for Flatpaks (user and system) and system packages, each
  one on its own or all at once. A click opens an update's details: the
  installed and the new version, what is new, download and installed size,
  source, and for packages the advisory (security tag, CVEs, bug links,
  restart need) – only what Flatpak, PackageKit and AppStream provide.
  Every update shows its own state: waiting, progress, done, failed with
  the error, or waiting for the restart. Flatpaks are updated right away;
  system packages through PackageKit right away, at the next restart
  (offline update, like Discover) or as asked each time – as set on the
  settings app's Update page.
- **What an update needs afterwards**, per update (a tag and a line in
  its details) and for all of them under the title ("Restart required",
  "Log out required", "Restart app Krita", "No restart needed"):
  - the computer: kernel and kernel modules, firmware and microcode,
    glibc, systemd, D-Bus, Mesa and other graphics drivers, the boot
    chain, and whatever PackageKit's update information asks for
    (`restart` of `GetUpdateDetail`: system, security system);
  - logging out: Plasma, KWin, Qt, KDE Frameworks, PipeWire, portals,
    Xwayland, and PackageKit's session restarts;
  - the app: an open app (Flatpaks from `flatpak ps`, packaged apps from
    their running program) and PackageKit's application restarts;
  - nothing otherwise. The rules live in `src/updatepolicy.cpp`; after
    installing right away `dnf needs-restarting -r` fills gaps.
  After installing the page offers only what is needed: "Restart now" or
  "Later", "Log out", "Restart app" for each updated open app (quit and
  started again) – and nothing when no update needs it. A restart that is
  due is remembered for this boot (PlasmaDiscoverUpdates
  `[ReBreezeState]`), so the tray and the settings page show it too.
- **Update icon in the tray**: `rebreeze-store --notifier` runs in the
  background (started with the session from
  `~/.config/autostart/org.kde.rebreeze.store.notifier.desktop`). It looks
  for updates as often and at the time of day set on the settings app's
  Update page (missed times are caught up), and again after the store was
  closed or PackageKit reports new updates. With automatic updates on it
  downloads or installs them by itself, like Discover's unattended
  updates – not while paused, not on a metered connection unless allowed.
  Everything goes through PackageKit, whose polkit rules let the active
  session update and prepare offline updates without a password: no
  dnf-automatic, no system timer, nothing that needs root. While there are
  updates it shows an icon with their number ("3 updates available") and
  a notification for new ones (off, or only for security updates, as set);
  when a restart or logging out is due it shows that, with "Restart now"
  in its menu. A click opens the store on its updates page, the context
  menu has "Check now" and "Open Store".
- Jobs run one after another and show their progress in the sidebar.
  Packages go through PackageKit with KDE's usual password prompt,
  Flatpaks through the `flatpak` tool.

```bash
./store.sh install     # build in the toolbox and install to ~/.local
./store.sh run         # build and start from the build folder
./store.sh uninstall
rebreeze-store --updates          # open on the updates page
rebreeze-store --notifier         # the update watcher (a second call checks now)
rebreeze-store org.kde.krita      # open one app
```

`apps/store/tests/run.sh [binary of the test build] [folder for screenshots]`
(default `~/.cache/rebreeze/store-test-build/rebreeze-store`, see README.md) opens the
window in a throw-away session and walks through the pages (start page,
a category, search, an app, installed, updates), then made-up updates
with every kind of restart, installing now, at the restart and as asked,
the offers after installing, pause, metered connections and the tray.
The system bus is a private one with a made-up PackageKit
(`tests/fake-packagekit.py`); it never installs or removes anything.
`REBREEZE_TEST_SCHEME=dark|light` and `REBREEZE_TEST_LANGUAGE=de` choose
the colours and the language.
