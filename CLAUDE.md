# Guardrails

Rules for every session and every agent working in this repository. They
protect the user's real desktop and files. Pass them on word for word to
any subagent that builds, tests or runs something.

## Never touch the real system or session

- Tests and experiments run only in a throw-away session: a nested
  `kwin_wayland --virtual`, a private D-Bus session, a private
  `XDG_CONFIG_HOME`, `XDG_DATA_HOME`, `XDG_CACHE_HOME` and `XDG_RUNTIME_DIR`.
  Prefer the apps' own `apps/<app>/tests/run.sh`, which already do this.
- Do not install, enable or apply anything in the user's real session
  without asking first: no `./install.sh`, `./<app>.sh install`,
  `./files.sh picker on`, panel or plasmoid changes, colour schemes,
  KWin scripts or effects, portal configuration, `~/.config` edits.
- No `sudo`, no system packages, no changes outside the repository, the
  build folders (`~/.cache/rebreeze`) and the session's scratch folder.
- No real-system tests for hardware and system services (Bluetooth,
  printers, sound, network, updates). The isolated stand-ins in
  `apps/settings/tests/run.sh` (fake BlueZ, private CUPS, …) are enough;
  store updates are only simulated (`REBREEZE_STORE_TEST`).
- Screenshots and test data must not show the user's real name or private
  files: use test users and test folders.

## Private D-Bus sessions: the document portal

A private D-Bus session can start its own `xdg-document-portal`. Two
dangers:

1. **It unmounts the real portal** if the bus shares the real runtime
   folder (`/run/user/1000`). Flatpak apps then fail to open files.
2. **It deletes real files.** In a private runtime folder it mounts
   `<runtime>/doc`, a *live view of the user's real files*. Deleting
   through it (`rm -rf <runtime>`, `rm -rf <runtime>/*`) deletes the
   originals. This has happened: dozens of the user's files were lost.

Therefore, in every script that starts a private bus:

```bash
TMP=$(mktemp -d)
mkdir -p "$TMP/runtime"; chmod 700 "$TMP/runtime"
: >"$TMP/runtime/doc"                     # a plain file: the portal cannot mount here
export XDG_RUNTIME_DIR="$TMP/runtime"     # BEFORE dbus-run-session, not inside it
unset DBUS_SESSION_BUS_ADDRESS
cleanup() {
    fusermount3 -u -z "$TMP/runtime/doc" 2>/dev/null
    rm -rf --one-file-system "$TMP"       # never crosses into a mount
}
trap cleanup EXIT
dbus-run-session -- …
```

- Never delete a private runtime folder (or anything below it) with plain
  `rm -rf`. When in doubt, leave it.
- Before removing anything, check that no `fuse.portal` mount is below it:
  `findmnt -t fuse.portal`.
- Only kill test processes whose `/proc/<pid>/environ` shows the private
  `XDG_RUNTIME_DIR`, never the user's own.
- After every test run check that the real portal is still there:
  `findmnt /run/user/1000/doc` must show `fuse.portal`. If not, repair it
  with `systemctl --user restart xdg-document-portal.service` and tell
  the user.

## Deleting

- Delete only what this session created itself, and never through a
  mount, symlink or path that could lead outside it.
- Never recover, overwrite or "restore" the user's files in other
  repositories or folders without asking.
