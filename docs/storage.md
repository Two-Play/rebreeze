# Storage

[← back to the README](../README.md)

![Storage](screenshots/storage.png)

`apps/storage` (`rebreeze-storage`) shows what takes space on the disks and
frees it safely. The navigation on the left has **Overview**, **Clean up**,
**Snapshots** and **Automatic**, and below them how much is free on the
system disk.

## Why its own app, not a page in Settings

- It has a part without a window, `rebreeze-storage --auto`, which a
  systemd user timer starts every hour for the automatic clean-up and the
  low-space warning. That part should not load the whole Settings app.
- Looking through the home folder, finding duplicates and asking snapper,
  flatpak, podman and docker takes time and runs in worker threads; the
  clean-up has 15 categories with their own items and confirmations. That
  is a tool of its own, not one settings page.
- Its tests need many stand-ins (a fake home, a fake system root, fake
  snapper, dnf, flatpak, podman, …, a fake pkexec). They stay apart from
  the Settings tests, which are unchanged.
- The drives' health stays in Settings (Drive health); a link from the
  Settings app's System page to this app would be a small follow-up.

## Overview

- **Disks**: every mounted disk (Btrfs subvolumes of one disk are one
  entry, e.g. `/` and `/home`) with used and free space, its mount points
  and file system. The bar turns red below 10 % free.
- **What takes the space**: one bar and a list for the disks of the system
  and the home folder: apps (RPM, from `rpm -qa`), apps (Flatpak: the
  system's and the user's installation and `~/.var/app`), Btrfs snapshots
  (once snapper said their size), documents, pictures, videos, music,
  downloads, caches, Trash, other files of the home folder, and System for
  the rest of the used space.
- **Largest folders and files** in the home folder, each with **Show in
  Files**. A folder is shown where its space really is: not a folder whose
  content is mostly in one subfolder (that one is shown instead).
- A warning at the top when space runs low, with a way to the clean-up.

The home folder is measured like `du`: the space on the disk, hard links
once, never following symbolic links, never into another mounted file
system.

## Clean up

Each category is a card with its size, what is chosen, a button and, when
opened, what it is, its options and every item with a check box. Items
that must stay are greyed out with the reason. **Nothing is removed before
a dialog said what goes, how much, and whether it can be restored.**

| Category | What goes | Chosen at first | How |
|---|---|---|---|
| Trash | everything, or only what lies in it longer than N days | all | removed for good |
| App caches | `~/.cache`, one item per app | all except caches of running apps (open files or the program's name) and this app's own | removed for good |
| Thumbnails | `~/.cache/thumbnails` | all | removed for good |
| Old downloads | files in Downloads not changed for N days (90) | none | to the Trash |
| Btrfs snapshots | see below | the timeline's | `pkexec snapper` |
| Flatpak leftovers | runtimes no app needs; data in `~/.var/app` of removed apps | runtimes; data not | `flatpak uninstall` (its own polkit for the system installation); data removed |
| Container images | podman and Docker images no container uses, stopped containers | images left over from builds | `podman`/`docker rm`, `rmi`; toolboxes always stay |
| Docker Desktop | the size of its virtual disk | – | only shown; its limit is set in Docker Desktop |
| Old IDE versions | `~/.local/share/JetBrains/<product><version>` | all but the newest of each IDE and versions in use | removed for good |
| System logs | the journal older than N weeks (4) | yes | `pkexec journalctl --vacuum-time` |
| Package cache | dnf's downloaded packages and lists | yes | `pkexec dnf clean all` |
| Old kernels | kernels beyond the newest N (2) | the older ones | `pkexec dnf remove`; the running kernel never |
| Crash reports | `/var/lib/systemd/coredump` | all | `pkexec rm` of exactly those files |
| Duplicate files | same content in chosen folders (size, then a hash of the start, then of the whole file) | all copies but the oldest | to the Trash; one copy of each always stays |
| Large old files | your files over N MiB (500) not used for N days (180) | none | to the Trash |

Everything that needs administrator rights runs the system's own tool
with its full path through `pkexec`, so polkit asks for the password.
Closing the password dialog cancels and says so. Nothing is ever deleted
through a link: removing stays inside the category's folder and its file
system, and links are removed, not followed.

## Snapshots

The page lists every snapper configuration as snapper names it (nothing
assumes a configuration called `root`). Each one shows its subvolume, its
snapshots and their size (needs Btrfs quotas), and its timeline limits.

- Timeline snapshots are chosen. Snapshots made by hand (with a
  description like "vor plasma") are marked **Made by hand** and stay
  unless you choose them; the confirmation then says how many of those
  are included. Snapshots made around software changes (dnf's pre/post)
  are not chosen. The current system (0) and the default snapshot never
  show up.
- **Delete** runs `snapper -c <config> delete --sync <numbers>` with
  administrator rights, one call per configuration.
- **The timeline keeps at most**: hourly, daily, weekly, monthly and yearly
  limits, **Suggested limits** (5, 7, 2, 1, 0) and **Apply limits**
  (`snapper -c <config> set-config TIMELINE_LIMIT_…`). Snapper's own
  clean-up then keeps the timeline at that size.
- If snapper does not let the user read the snapshots, **Read as
  administrator** reads them once with the password.

## Automatic clean-up

`./storage.sh install` sets up `rebreeze-storage.timer`, a systemd user
timer that starts `rebreeze-storage --auto` every hour. Nothing is set up
any other way.

- **Clean up automatically** (off at first), **How often**: every day, week
  or month.
- **Rules**: the Trash older than 30 days, caches not used for 30 days
  (never those of running apps), old thumbnails, and old downloads (off at
  first; they go to the Trash).
- **Also when space runs low**: the rules run as soon as a disk is nearly
  full, not only on schedule.
- **Low-space warning** (on): a notification when the disk of the system or
  of the home folder has less than 10 % free, an urgent one below 5 %
  (shown even when notifications are silenced). It comes again when it
  gets worse, otherwise at most once a day; clicking it opens the app.
- **Run the rules now**, after a confirmation.

The automatic part never does anything that needs the password.

Settings: `~/.config/rebreeze-storagerc`.

## Build, test, install

```bash
./storage.sh run          # build in the toolbox and start
./storage.sh test shots   # unit test and window test (dark, light, German)
./storage.sh install      # to ~/.local, with the hourly timer
./storage.sh uninstall
```

The tests run in a throw-away session: a private D-Bus bus, a private
runtime folder (with a plain file `doc`, so no document portal can mount
there), a test home with private configuration, cache and data folders,
filled by `tests/fixture.sh` with small files in every category. A fake
system root stands in for `/proc` (two running programs), dnf's cache, the
journal and the coredumps; fake mounts give the disk sizes. The system's
tools (snapper, btrfs, flatpak, journalctl, dnf, rpm, podman, docker,
coredumpctl, rm and pkexec) are one fake script that only writes down what
would be run. In test mode the app runs no program from anywhere else.
A file outside the test home, with links to it from the caches, must
survive every run.

The tests use a build of their own, the test build
(`~/.cache/rebreeze/storage-test-build`, `-DREBREEZE_TEST_HOOKS=ON`). Only
it knows the switches `REBREEZE_STORAGE_TEST`, `_ROOT`, `_FAKEBIN`,
`_ELEVATE`, `_MOUNTS`, `_NOTIFYLOG`, `_TEST_QML` and `_SHOTS`; in the normal
(installed) build their names are not even in the program, so nothing can
redirect it to another root, other tools or another elevation helper.
`tests/run.sh` refuses a program without them (`--has-test-hooks`), and
`./storage.sh install` installs only the normal build. Outside the tests
`pkexec` and every program it runs as root come from the system's folders
(`/usr/bin`, `/usr/sbin`, `/bin`, `/sbin`), never through `PATH`.

The unit test checks the sizes, each category's choices and what its
clean-up removes, that a forged item (a toolbox, the running kernel, every
copy of a duplicate, a path with `..`) is still refused, that every
administrator action goes through the helper, and the automatic rules and
warnings. The window test uses the window like a person (confirmations,
Cancel, a clean-up, snapshots and their limits, the automatic page) and
saves pictures.

What only the real system can show: real snapper permissions and quota
sizes, the password dialog, flatpak's and podman's own answers, notifications
on the desktop, and the timer running every hour.
