#!/bin/bash
# Runs the backup app's tests in a throw-away session: a private D-Bus
# session bus, private configuration, data, cache, state and runtime
# folders (with a plain file "doc", so no document portal can mount the
# user's files there), and a test home with generated files. Backups go to
# folders in the scratch folder; the "drive" is a folder too. snapper and
# secret-tool are fakes (tests/fakes); no real drive, snapshot, password
# store or polkit is touched.
#
#   apps/backup/tests/run.sh unit [build folder]
#       the unit test (backuptest): the full backup cycle with real rsync
#       (and restic, if REBREEZE_BACKUP_RESTIC names one)
#   apps/backup/tests/run.sh window [build folder] [folder for screenshots]
#       tests/pages.qml in a nested KWin without its own window
#
# The build folder is the test build (default
# ~/.cache/rebreeze/backup-test-build, cmake -DREBREEZE_TEST_HOOKS=ON): only
# it knows the fake snapper, password store, drives and clock. A normal
# build would use the real ones, so the script refuses it.
#
#   REBREEZE_TEST_SCHEME=light   the light colour scheme (default: dark)
#   REBREEZE_TEST_LANGUAGE=de    the German translation
#   REBREEZE_BACKUP_RESTIC=…     a restic binary for the tests
set -u
MODE=${1:?unit or window}
case $MODE in unit | window) ;; *) echo "unit or window" >&2; exit 2 ;; esac
BUILD=${2:-${XDG_CACHE_HOME:-$HOME/.cache}/rebreeze/backup-test-build}
BUILD=$(cd "$BUILD" 2>/dev/null && pwd) || { echo "no build folder: ${2:-backup-test-build}" >&2; exit 2; }
[ "$MODE" = unit ] && PROG="$BUILD/backuptest" || PROG="$BUILD/rebreeze-backup"
# only a test build (cmake -DREBREEZE_TEST_HOOKS=ON, tools/build.sh) obeys
# the test switches; a normal or installed program ignores them and would
# use the real snapper, password store and drives
if ! "$PROG" --has-test-hooks >/dev/null 2>&1; then
    echo "$PROG is no test build (or missing): its test switches are compiled out. Use the test build, ~/.cache/rebreeze/backup-test-build (tools/build.sh: rebreeze_test_build)." >&2
    exit 2
fi
SHOTS=${3:-}
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../../.." && pwd)
[ -n "$SHOTS" ] && mkdir -p "$SHOTS" && SHOTS=$(cd "$SHOTS" && pwd)

# short: some services cannot make sockets under long paths
TMP=$(mktemp -d /tmp/rbbackup.XXXXXX)
mkdir -p "$TMP/config" "$TMP/cache" "$TMP/state" "$TMP/data" "$TMP/runtime" "$TMP/fakebin" "$TMP/snapper" "$TMP/secrets" "$TMP/drive"
chmod 700 "$TMP/runtime"
# a plain file where the document portal would mount the user's files
: >"$TMP/runtime/doc"
cleanup() {
    fusermount3 -u -z "$TMP/runtime/doc" 2>/dev/null
    # never through a mount into the user's files
    if findmnt -rn -o TARGET | grep -q "^$TMP/"; then
        echo "WARNING: a mount is left below $TMP – not removed" >&2
        return
    fi
    # backups keep read-only folders read-only
    chmod -R u+w "$TMP" 2>/dev/null
    rm -rf --one-file-system "$TMP"
}
trap cleanup EXIT

cp "$HERE/fakes/secret-tool" "$HERE/fakes/snapper" "$TMP/fakebin/"

# ---- the fake Btrfs world: snapper configs "conf" (/) and "home" (/home) ----
# /home is $TMP/home here, the test user's home $TMP/home/test
HOMEDIR="$TMP/home/test"
mkdir -p "$HOMEDIR" "$TMP/root"
snap() {   # snap <subvolume> <number> <relative file> <text>
    mkdir -p "$1/.snapshots/$2/snapshot/$(dirname "$3")"
    printf '%s\n' "$4" >"$1/.snapshots/$2/snapshot/$3"
}
snap "$TMP/root" 1 etc/fstab "# fstab, snapshot 1"
snap "$TMP/root" 2 etc/fstab "# fstab, snapshot 2"
snap "$TMP/root" 3 etc/hosts "127.0.0.1 localhost"
snap "$TMP/root" 4 etc/hosts "127.0.0.1 localhost test"
snap "$TMP/home" 1 test/Documents/from-snapshot.txt "from snapshot 1"
snap "$TMP/home" 2 test/Documents/from-snapshot.txt "from snapshot 2"
snap "$TMP/home" 3 test/Pictures/holiday.txt "holiday list"
GB=1073741824
cat >"$TMP/snapper/list-configs.json" <<EOF
{ "configs": [ { "config": "conf", "subvolume": "$TMP/root" }, { "config": "home", "subvolume": "$TMP/home" } ] }
EOF
cat >"$TMP/snapper/list-conf.json" <<EOF
{ "conf": [
  { "subvolume": "/", "number": 0, "default": false, "active": false, "date": "", "user": "", "used-space": 0, "cleanup": "", "description": "current", "userdata": null },
  { "subvolume": "/", "number": 1, "default": false, "active": false, "type": "pre", "date": "2026-12-01 10:02:11", "user": "root", "used-space": $((7 * GB)), "cleanup": "number", "description": "dnf upgrade", "userdata": null },
  { "subvolume": "/", "number": 2, "default": false, "active": false, "type": "post", "pre-number": 1, "date": "2026-12-01 10:09:40", "user": "root", "used-space": $((3 * GB / 2)), "cleanup": "number", "description": "dnf upgrade", "userdata": null },
  { "subvolume": "/", "number": 3, "default": false, "active": false, "type": "single", "date": "2026-12-06 08:00:01", "user": "root", "used-space": $((GB / 3)), "cleanup": "timeline", "description": "timeline", "userdata": null },
  { "subvolume": "/", "number": 4, "default": true, "active": true, "type": "single", "date": "2026-12-07 08:00:01", "user": "root", "used-space": $((GB / 8)), "cleanup": "timeline", "description": "timeline", "userdata": { "important": "yes" } }
] }
EOF
cat >"$TMP/snapper/list-home.json" <<EOF
{ "home": [
  { "subvolume": "/home", "number": 0, "date": "", "used-space": 0, "description": "current", "cleanup": "", "type": "single" },
  { "subvolume": "/home", "number": 1, "type": "single", "date": "2026-12-05 12:00:00", "used-space": $((12 * GB)), "cleanup": "timeline", "description": "timeline" },
  { "subvolume": "/home", "number": 2, "type": "single", "date": "2026-12-06 12:00:00", "used-space": $((5 * GB)), "cleanup": "timeline", "description": "timeline" },
  { "subvolume": "/home", "number": 3, "type": "single", "date": "2026-12-07 08:00:00", "used-space": $((GB / 4)), "cleanup": "timeline", "description": "timeline" }
] }
EOF
for c in conf home; do
    cat >"$TMP/snapper/get-config-$c.json" <<EOF
{ "SUBVOLUME": "/", "FSTYPE": "btrfs", "QGROUP": "1/0", "TIMELINE_CREATE": "yes", "TIMELINE_CLEANUP": "yes",
  "TIMELINE_LIMIT_HOURLY": "10", "TIMELINE_LIMIT_DAILY": "10", "TIMELINE_LIMIT_WEEKLY": "0",
  "TIMELINE_LIMIT_MONTHLY": "10", "TIMELINE_LIMIT_YEARLY": "10", "NUMBER_LIMIT": "50" }
EOF
done

# ---- colours, glass, translation (window only) ----
if [ "${REBREEZE_TEST_SCHEME:-dark}" = light ]; then
    cp "$REPO/colors/ReBreezeEisblauLight.colors" "$TMP/config/kdeglobals"
else
    cp "$REPO/colors/ReBreezeEisblau.colors" "$TMP/config/kdeglobals"
fi
ICONS=$(sed -n '/^\[Icons\]/,/^\[/s/^Theme=//p' "$HOME/.config/kdeglobals" 2>/dev/null | head -1)
printf '\n[Icons]\nTheme=%s\n' "${ICONS:-breeze}" >>"$TMP/config/kdeglobals"
printf '[Glass]\nTransparency=true\nBlur=true\n' >"$TMP/config/rebreezerc"
if [ "$MODE" = window ]; then
    magick -size 1280x800 gradient:'#3a6ea5-#c06c84' "$TMP/wallpaper.png"
    printf '[Containments][1]\nactivityId=\nlastScreen=0\nplugin=org.kde.desktopcontainment\nwallpaperplugin=org.kde.image\n\n[Containments][1][Wallpaper][org.kde.image][General]\nImage=file://%s\n' \
        "$TMP/wallpaper.png" >"$TMP/config/plasma-org.kde.plasma.desktop-appletsrc"
fi
if [ -f "$BUILD/rebreeze-backup.mo" ]; then
    mkdir -p "$TMP/data/locale/de/LC_MESSAGES"
    cp "$BUILD/rebreeze-backup.mo" "$TMP/data/locale/de/LC_MESSAGES/"
fi

export XDG_RUNTIME_DIR="$TMP/runtime"
unset DBUS_SESSION_BUS_ADDRESS

dbus-run-session -- bash -c '
    TMP=$1 MODE=$2 BUILD=$3 SHOTS=$4 HERE=$5
    export XDG_CONFIG_HOME="$TMP/config" XDG_CACHE_HOME="$TMP/cache" XDG_STATE_HOME="$TMP/state"
    export XDG_DATA_HOME="$TMP/data" XDG_DATA_DIRS="$HOME/.local/share:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
    export XDG_CURRENT_DESKTOP=KDE
    export HOME="$TMP/home/test" USER=test LOGNAME=test
    export REBREEZE_BACKUP_TEST=1 REBREEZE_TEST_SCRATCH="$TMP" REBREEZE_BACKUP_HOST=testhost
    export REBREEZE_BACKUP_SNAPPER="$TMP/fakebin/snapper" FAKE_SNAPPER="$TMP/snapper"
    export REBREEZE_BACKUP_SECRET_TOOL="$TMP/fakebin/secret-tool" FAKE_SECRETS="$TMP/secrets"
    export REBREEZE_BACKUP_TEST_DRIVES="TEST-DRIVE-1|Backup drive|$TMP/drive"
    export REBREEZE_BACKUP_TEST_DISK="$((256 * 1073741824)),$((9 * 1073741824))"
    export REBREEZE_BACKUP_NOW=2026-12-07T09:00:00
    cd "$HOME"
    L=${REBREEZE_TEST_LANGUAGE:-en}; [ "$L" = de ] && LANG=de_DE.UTF-8 || LANG=en_US.UTF-8
    if [ "$MODE" = unit ]; then
        LANGUAGE=en LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8 QT_QPA_PLATFORM=offscreen \
            timeout ${REBREEZE_TEST_TIMEOUT:-300} "$BUILD/backuptest" >"$TMP/app.log" 2>&1
        echo $? >"$TMP/status"
    else
        kwin_wayland --virtual --width 1280 --height 800 --socket rbtest-backup --no-lockscreen >"$TMP/kwin.log" 2>&1 &
        K=$!
        sleep 3
        LANGUAGE=$L LANG=$LANG LC_ALL=$LANG QT_FORCE_STDERR_LOGGING=1 WAYLAND_DISPLAY=rbtest-backup QT_QPA_PLATFORM=wayland \
            REBREEZE_BACKUP_TEST="$HERE/pages.qml" REBREEZE_BACKUP_SHOTS="$SHOTS" \
            timeout ${REBREEZE_TEST_TIMEOUT:-300} "$BUILD/rebreeze-backup" >"$TMP/app.log" 2>&1
        echo $? >"$TMP/status"
        kill $K; sleep 1; kill -9 $K 2>/dev/null
    fi
' _ "$TMP" "$MODE" "$BUILD" "$SHOTS" "$HERE" </dev/null >/dev/null 2>&1

if [ "$MODE" = unit ]; then
    grep -E "^(PASS|FAIL|SKIP|Totals)|Loc:|Actual|Expected|QWARN|QDEBUG" "$TMP/app.log" | grep -v "^PASS"
    grep -cE "^PASS" "$TMP/app.log" | sed 's/^/passed functions: /'
else
    grep -E "PASS|FAIL|RESULT|SHOT" "$TMP/app.log" | sed -E 's/^.*(PASS|FAIL|RESULT|SHOT)/\1/'
    grep -E "qrc:|TypeError|ReferenceError|file:" "$TMP/app.log" | grep -v /usr/ | sort -u | head -30
fi
[ -n "${REBREEZE_TEST_LOG:-}" ] && cp "$TMP/app.log" "$REBREEZE_TEST_LOG"
# nothing the app may never do
[ -s "$TMP/snapper/refused" ] && { echo "FAIL the app asked snapper to change something:"; cat "$TMP/snapper/refused"; echo 1 >"$TMP/status"; }
# the user's real document portal must still be there
if [ -d "/run/user/$(id -u)/doc" ] && ! findmnt "/run/user/$(id -u)/doc" >/dev/null 2>&1; then
    echo "WARNING: the document portal at /run/user/$(id -u)/doc is not mounted any more" >&2
fi
exit "$(cat "$TMP/status" 2>/dev/null || echo 1)"
