# Backup

[← back to the README](../README.md)

![Backup](screenshots/backup.png)

`apps/backup` (`rebreeze-backup`) backs up the home folder, or chosen
folders, to a USB drive, a folder or a network share, on a schedule, and
restores files from it. It also shows the system's own Btrfs snapshots
(snapper), read-only. The navigation on the left has **Overview**,
**Restore**, **System snapshots** and **Setup**, with the last backup at a
glance above Setup.

## What it does

- **Overview**: whether the files are backed up, the last backup ("12/7/26
  10:00 AM, 5 minutes ago") and the next one ("in 55 minutes", "when the
  drive is plugged in"), the target with its free space and what the
  backups take, a running backup's progress, and anything that needs
  attention: a failed backup (with **Try again**), a backup that is older
  than the warning time, a drive that is not plugged in, a paused schedule
  (battery, metered network), restic missing, the background part not
  installed. Below, the backups at the target with the space each one
  needed (**+4.8 KiB**) and, with rsync, the space removing it would free,
  and the history of the last runs.
- **Restore**: the backups as a timeline on the left (newest on top, by
  day). The chosen backup opens like a folder, at the home folder; picking
  another backup keeps the folder. A preview shows text and pictures. A
  file or folder goes back to **its place** or **to another folder**. If
  something with that name is there now, the app asks: **keep both** (the
  restored copy gets the backup's date in its name, "report (restored
  2026-12-07 09.00).txt") or **replace** (what is there goes to the trash,
  so nothing is lost). **Older versions…** lists each different version of
  one file in all backups. The search looks through this backup or all of
  them.
- **System snapshots**: the snapper configs (System `/` and Home `/home`) as
  tabs, the disk's free space and how much the snapshots hold alone, a red
  warning when the disk is nearly full (under 10 % or 5 GB free), the
  timeline limits, and the list of snapshots with their date, what made
  them (a timeline snapshot, before/after an update) and their size. A
  snapshot opens like a folder, read-only; files are copied out of it into
  the home folder or to another folder.
- **Setup**: the whole home folder or chosen folders; what to leave out
  (caches and thumbnails, the trash, Flatpak apps and their data – on by
  default –, Downloads and build folders, and own rules such as `*.iso` or
  `~/Videos`); where to (a drive from the list of plugged-in drives, a
  folder, or a network share as `sftp://…` or `smb://…`); the backup tool;
  encryption with its password; when (every hour, day or week, when the
  drive is plugged in, or only by hand), waiting on battery and on metered
  networks; how many hourly, daily, weekly and monthly backups to keep
  (default 24, 7, 4, 12), with how many would go at the next clean-up;
  after how many days a missing backup is warned about (default 7); and the
  window's theme.

## The engine: restic, or rsync

The app writes no backup format of its own. It drives one of two proven
tools:

- **restic** (preferred, used when it is installed): a repository of
  deduplicated, compressed chunks. Every backup is a full snapshot that only
  stores what changed, even when files move; backups can be removed in any
  order; it can encrypt; it reads SFTP servers by itself. It is in the
  Fedora repositories (`restic`). Without a password the repository is made
  with `--insecure-no-password` (restic 0.17 or later); with one, restic
  reads it itself through `--password-command`, so it never lands in a file.
- **rsync** with `--link-dest` (when restic is missing): every backup is a
  plain folder `<target>/rebreeze-backup-rsync/<computer>/<date>`; files that
  did not change are hard links to the backup before, so they take no space
  again. Readable with any file manager, but neither encrypted nor
  deduplicated across files, and only to folders (a share is opened through
  KIO).

The app does not install restic. When it is missing the overview says so
and offers to open the Store; backups then use rsync. The **Backup tool**
setting can force either one.

restic keeps its repository in `<target>/rebreeze-backup` (or
`…/rebreeze-backup-encrypted` when encrypted: turning encryption on starts
a new repository, the old one stays). Its cache is in
`~/.cache/rebreeze-backup/restic`.

Both engines keep absolute paths and tag backups with the computer's name.
The retention rules are the app's own (the same as restic's `forget
--keep-hourly …`, always keeping the newest backup), so the setup can show
beforehand what a clean-up would remove; restic then removes the backups
with `forget --prune`, rsync by deleting their folders.

## Encryption

Only with restic. The password is typed twice (at least 8 characters) and
kept in the Secret Service (`org.freedesktop.secrets`: KWallet in Plasma,
GNOME Keyring elsewhere) through `secret-tool` under
`service=rebreeze-backup repository=<id>`, so scheduled backups run without
asking. The setup and the password dialog say plainly: **without the
password nobody can restore the backup**. Write it down and keep it apart
from the computer. On a new computer, typing the same password again opens
the old backups.

## The background part

`./backup.sh install` sets up three systemd user units (nothing runs in the
background before that; the overview says so):

- `rebreeze-backup.timer` looks every 15 minutes (and 5 minutes after start;
  missed checks run at the next start) and starts
- `rebreeze-backup.service`: `rebreeze-backup --scheduled` backs up if one is
  due by the schedule, unless the computer runs on battery (UPower) or a
  network target is on a metered network (NetworkManager), and cleans up
  after the retention rules. After a failure it tries again after an hour
  at most. It runs with low CPU and I/O priority.
- `rebreeze-backup-watch.service`: `rebreeze-backup --watch` follows drives
  through Solid (UDisks2) and backs up when the backup drive is plugged in
  (once an hour at most), mounting it like the file manager does.

A failed backup shows a notification ("Backup failed", with the reason);
a last backup older than the warning time shows "No recent backup", once a
day. The window and the background part share
`~/.local/state/rebreeze-backup/state.json` and a lock, so two backups never
run at once; the window follows the background part's runs.

`rebreeze-backup --now` backs up once without a window.

## System snapshots and the administrator

The snapshot list comes from `snapper --jsonout list-configs`, `list` and
`get-config`. A user may read them only if the snapper config allows it
(`ALLOW_USERS` or `ALLOW_GROUPS`, with `SYNC_ACL=yes` for the files);
otherwise the page says so. How much a snapshot holds alone needs Btrfs
quotas (`QGROUP`); without them the page says the space is not counted.

Everything that changes snapper needs the administrator and is marked with a
shield on its button: **Change…** of the timeline limits (`pkexec snapper -c
<config> set-config TIMELINE_LIMIT_…`; **Fewer** suggests 5 hourly, 7 daily
and nothing else), **Remove** of a snapshot (`pkexec snapper -c <config>
delete <n>`) and **Clean up by the limits** (`pkexec snapper -c <config>
cleanup timeline`). polkit asks for the password; nothing runs without it.
Restoring from a snapshot is a copy (`cp --reflink=auto`): into the home
folder by the user, files of the system only to another folder.

The disk filling up completely is what the warning is for: when snapshots
hold most of the disk, lower the timeline limits or remove old snapshots
before updates fail.

## Build, run, test

```bash
./backup.sh run           # build in the toolbox and start it
./backup.sh install       # install to ~/.local and set up the background part
./backup.sh uninstall     # remove it again (backups and settings stay)
./backup.sh test [shots]  # the tests below, optionally with screenshots
```

The tests run only in a throw-away session (`apps/backup/tests/run.sh`): a
private D-Bus bus, private XDG folders, a private runtime folder with a
plain file `doc` (so no document portal can mount the user's files there),
a test home `test` with generated files, and a nested `kwin_wayland
--virtual` for the window. Backups go to folders in the scratch folder; the
"drive" is a folder too. `snapper` and `secret-tool` are fakes
(`tests/fakes`): the fake snapper answers from JSON and refuses every
change, the fake password store keeps files in the scratch folder, and
`pkexec` is never run – in test mode the administrator commands are only
recorded and compared. restic for the tests comes from
`REBREEZE_BACKUP_RESTIC` (for example `restic` from `dnf download restic`,
unpacked; nothing is installed); without it the restic parts are skipped.

The tests use a build of their own, the test build
(`~/.cache/rebreeze/backup-test-build`, `-DREBREEZE_TEST_HOOKS=ON`). Only
it knows the test switches (`REBREEZE_BACKUP_TEST`, `_NOW`, `_HOST`,
`_SNAPPER`, `_SECRET_TOOL`, `_TEST_DRIVES`, `_TEST_DISK`, `_SHOTS` and the
program overrides `REBREEZE_BACKUP_<PROGRAM>` such as `_RESTIC`); the
normal (installed) build ignores them, their names are not even in it.
`tests/run.sh` refuses a program without them (`--has-test-hooks`), and
`./backup.sh install` installs only the normal build. Outside the tests
`pkexec snapper` runs with both programs' full paths from the system's
folders, never found through `PATH`.

- `backuptest` (unit test, real rsync and restic): two backups with
  changes and a deleted folder, exclusions (caches, trash, Flatpak data,
  downloads, build folders, an own pattern), not due after 30 minutes,
  paused on battery, the timeline, previews, search in one and all backups,
  versions of a file, restoring a file (keep both, replace into the trash)
  and a deleted folder (in place and elsewhere), retention (6 hourly backups
  on one day keep 3), an encrypted repository (no password, the password from
  the fake store, nothing readable at the target, a wrong password), a
  failure notification and the retry after an hour, the "No recent backup"
  warning once a day, a backup on drive plug-in, and the fake snapper.
- `pages.qml` (the window, dark, light and German): the whole flow from
  setting up to restoring, a pulled-out drive, an old backup, and the system
  snapshots with their administrator actions.

## What only the real system can show

- restic against a real USB drive (mounting through UDisks2), an SFTP server
  and an SMB share through kio-fuse
- KWallet's Secret Service asking to be unlocked when the password is stored
- the systemd timer and the drive watcher in a real session, and the
  notifications in Plasma
- UPower's battery and NetworkManager's metered state
- real snapper with Btrfs quotas, `ALLOW_USERS`, and the polkit dialog for
  `pkexec snapper`
