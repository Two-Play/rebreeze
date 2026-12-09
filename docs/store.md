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
  system packages are downloaded through PackageKit and installed at the
  next restart, like Discover's offline updates.
- **Update icon in the tray**: `rebreeze-store --notifier` runs in the
  background (started with the session from
  `~/.config/autostart/org.kde.rebreeze.store.notifier.desktop`), looks
  for updates two minutes after login and then every six hours, and again
  after the store was closed or PackageKit reports new updates. While
  there are updates it shows an icon with their number in the tooltip
  ("3 updates available"); otherwise it stays hidden. A click opens the
  store on its updates page, the context menu has "Check now" and
  "Open Store".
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

`apps/store/tests/run.sh [binary] [folder for screenshots]` opens the
window in a throw-away session and walks through the pages (start page,
a category, search, an app, installed, updates). It never installs or
removes anything.
