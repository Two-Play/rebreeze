#!/bin/bash
# Runs tests/pages.qml in a throw-away session: a nested KWin without its
# own window, a private D-Bus session bus, a private home, configuration,
# data and runtime folder. The clipboard is the nested KWin's own, with test
# entries only: the real clipboard, its history, the real shortcuts and
# the real session are not read or touched.
#
# In that session run: the bridge plasmoid in plasmawindowed (with Klipper's
# own history model, which there records the test session's clipboard into
# the private data folder), and the popup program, with pasting turned on in
# its private configuration as "./clipboard.sh paste on" does for real.
#
#   apps/clipboard/tests/run.sh [rebreeze-clipboard of the test build] [folder for screenshots]
#   REBREEZE_TEST_NOPASTE=1     pasting left off (the default): the popup only copies
#   REBREEZE_TEST_KLIPPER=fake  without the bridge, with a stand-in for Klipper's
#                               D-Bus interface (tests/fake-klipper.py): text only
#   REBREEZE_TEST_SCHEME=light  REBREEZE_TEST_LANGUAGE=de
set -u
APP=${1:-${XDG_CACHE_HOME:-$HOME/.cache}/rebreeze/clipboard-test-build/rebreeze-clipboard}
# only a test build (cmake -DREBREEZE_TEST_HOOKS=ON, tools/build.sh) obeys
# the test switches; a normal or installed program ignores them
if ! "$APP" --has-test-hooks >/dev/null 2>&1; then
    echo "$APP is no test build (or missing): its test switches are compiled out. Use the test build, ~/.cache/rebreeze/clipboard-test-build (tools/build.sh: rebreeze_test_build)." >&2
    exit 2
fi
SHOTS=${2:-}
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../../.." && pwd)
QML="$HERE/pages.qml"
[ -n "$SHOTS" ] && mkdir -p "$SHOTS" && SHOTS=$(cd "$SHOTS" && pwd)
TMP=$(mktemp -d)
# SAFETY: a private D-Bus session can start its own xdg-document-portal,
# which mounts a live view of the user's real files at
# $XDG_RUNTIME_DIR/doc; deleting through that view deletes the real files.
# A plain file "doc" keeps the portal from mounting there, and the clean-up
# never crosses into another file system (rm --one-file-system), after
# unmounting anything that got mounted anyway.
cleanup() {
    # services the private bus started stay behind: end those with this
    # test's runtime folder, nothing else
    for p in $(pgrep -u "$(id -u)"); do
        [ "$p" != $$ ] && (tr '\0' '\n' <"/proc/$p/environ") 2>/dev/null | grep -qxF "XDG_RUNTIME_DIR=$TMP/runtime" && kill "$p" 2>/dev/null
    done
    fusermount3 -u -z "$TMP/runtime/doc" 2>/dev/null
    rm -rf --one-file-system "$TMP"
}
trap cleanup EXIT
mkdir -p "$TMP/config" "$TMP/cache" "$TMP/state" "$TMP/share/icons" "$TMP/share/applications" "$TMP/share/plasma/plasmoids" "$TMP/runtime" "$TMP/home/Test folder"
chmod 700 "$TMP/runtime"
: >"$TMP/runtime/doc"   # see SAFETY above
# the installed ReBreeze icons, read-only through a link (rm never follows it)
[ -d "$HOME/.local/share/icons/ReBreezeFluent" ] && ln -s "$HOME/.local/share/icons/ReBreezeFluent" "$TMP/share/icons/ReBreezeFluent"
# the ReBreeze colours (dark, ice blue), or the light ones, or REBREEZE_TEST_COLORS=colors/<scheme>.colors
SCHEME="$REPO/colors/ReBreezeEisblau.colors"
[ "${REBREEZE_TEST_SCHEME:-}" = light ] && SCHEME="$REPO/colors/ReBreezeEisblauLight.colors"
cp "${REBREEZE_TEST_COLORS:-$SCHEME}" "$TMP/config/kdeglobals"
# pictures count as history in the test session (Klipper's setting)
printf '[General]\nIgnoreImages=false\n' >"$TMP/config/klipperrc"
# pasting is off until the user turns it on; most runs test it turned on
[ -z "${REBREEZE_TEST_NOPASTE:-}" ] && printf '[General]\nPaste=true\n' >"$TMP/config/rebreeze-clipboardrc"
echo "test file a" >"$TMP/home/Test folder/a.txt"
echo "test file b" >"$TMP/home/Test folder/b.txt"
echo "test file c" >"$TMP/home/Test folder/c.txt"
echo "test file d" >"$TMP/home/Test folder/d.txt"

# the bridge plasmoid, as it is in the repository
cp -r "$REPO/plasmoid/org.kde.rebreeze.clipboard" "$TMP/share/plasma/plasmoids/"
# the desktop file: the shortcuts' target and, with the last line, KWin's
# permission for the paste keys (what clipboard.sh writes)
PASTE="X-KDE-Wayland-Interfaces=org_kde_kwin_fake_input"
[ -n "${REBREEZE_TEST_NOPASTE:-}" ] && PASTE="X-ReBreeze-Paste=off"
{
    sed "s|@EXEC@|$APP|g; s|@PASTE@|$PASTE|; /^@KEY_/d" "$REPO/apps/clipboard/org.kde.rebreeze.clipboard.desktop.in"
} >"$TMP/share/applications/org.kde.rebreeze.clipboard.desktop"

# the German translation from the build folder (REBREEZE_TEST_LANGUAGE=de)
if [ -f "$(dirname "$APP")/rebreeze-clipboard.mo" ]; then
    mkdir -p "$TMP/share/locale/de/LC_MESSAGES"
    cp "$(dirname "$APP")/rebreeze-clipboard.mo" "$TMP/share/locale/de/LC_MESSAGES/"
fi

# a private home: nothing of the real one is read or written from here on
export HOME="$TMP/home"
export XDG_RUNTIME_DIR="$TMP/runtime"
unset DBUS_SESSION_BUS_ADDRESS DISPLAY

# set before the private bus starts: services it starts on demand must find
# the nested KWin. With the real session's WAYLAND_DISPLAY and a private
# runtime folder they abort, and every crash is reported to the real session
export WAYLAND_DISPLAY=rbtest-clip QT_QPA_PLATFORM=wayland
ulimit -c 0
dbus-run-session -- bash -c '
    export XDG_CONFIG_HOME="$1/config" XDG_CACHE_HOME="$1/cache" XDG_STATE_HOME="$1/state" XDG_DATA_HOME="$1/share"
    export XDG_CURRENT_DESKTOP=KDE QT_FORCE_STDERR_LOGGING=1
    export LANGUAGE=${REBREEZE_TEST_LANGUAGE:-en}
    # KWin looks the permission up in the desktop files
    kbuildsycoca6 >/dev/null 2>&1
    kwin_wayland --virtual --width 1280 --height 800 --socket rbtest-clip --no-lockscreen >"$1/kwin.log" 2>&1 &
    K=$!
    for _ in $(seq 100); do [ -S "$XDG_RUNTIME_DIR/rbtest-clip" ] && break; sleep 0.2; done
    # REBREEZE_TEST_DBUSLOG=<file>: what goes over the private bus (for debugging)
    [ -n "${REBREEZE_TEST_DBUSLOG:-}" ] && { dbus-monitor --session "interface=org.kde.rebreeze.clipboard" >"$REBREEZE_TEST_DBUSLOG" 2>&1 & sleep 0.3; }
    if [ "${REBREEZE_TEST_KLIPPER:-}" = fake ]; then
        python3 "$5/fake-klipper.py" "$1/klipper.log" >"$1/klipper.out" 2>&1 &
        for _ in $(seq 50); do [ -s "$1/klipper.log" ] && break; sleep 0.1; done
    else
        plasmawindowed org.kde.rebreeze.clipboard >"$1/bridge.log" 2>&1 &
        sleep 2
    fi
    REBREEZE_CLIPBOARD_TEST="$2" REBREEZE_CLIPBOARD_SHOTS="$4" REBREEZE_TEST_KLIPPERLOG="$1/klipper.log" \
        timeout ${REBREEZE_TEST_TIMEOUT:-170} "$3" >"$1/app.log" 2>&1
    echo $? >"$1/status"
    # the services first, then KWin: else they abort, and every crash is
    # reported to the real session
    for p in $(pgrep -u "$(id -u)"); do
        [ "$p" = $$ ] || [ "$p" = "$K" ] && continue
        tr "\0" "\n" <"/proc/$p/environ" 2>/dev/null | grep -qxF "DBUS_SESSION_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS" && kill "$p" 2>/dev/null
    done
    sleep 1
    kill $K; sleep 1; kill -9 $K 2>/dev/null
' _ "$TMP" "$QML" "$APP" "$SHOTS" "$HERE" </dev/null >/dev/null 2>&1

grep -E "PASS|FAIL|RESULT|SHOT|NOTE" "$TMP/app.log" | sed -E 's/^.*(PASS|FAIL|RESULT|SHOT|NOTE)/\1/' | sed "s|$TMP|<tmp>|g"
grep -E "qrc:|TypeError|ReferenceError|file:" "$TMP/app.log" | grep -v /usr/ | sed "s|$TMP|<tmp>|g" | sort -u | head -20
grep -E "TypeError|ReferenceError|is not a type|not installed|error when loading" "$TMP/bridge.log" 2>/dev/null | sed "s|$TMP|<tmp>|g" | sort -u | head -10
[ -n "${REBREEZE_TEST_LOG:-}" ] && { cat "$TMP/app.log"; echo "--- bridge"; cat "$TMP/bridge.log" 2>/dev/null; echo "--- klipper"; cat "$TMP/klipper.log" 2>/dev/null; } | sed "s|$TMP|<tmp>|g" >"$REBREEZE_TEST_LOG"
# the real document portal must still be mounted (see CLAUDE.md)
REAL_DOC="/run/user/$(id -u)/doc"
if [ -d "$REAL_DOC" ] && ! findmnt -t fuse.portal "$REAL_DOC" >/dev/null 2>&1; then
    echo "FAIL the real document portal ($REAL_DOC) is no longer mounted: systemctl --user restart xdg-document-portal.service"
    exit 1
fi
exit "$(cat "$TMP/status" 2>/dev/null || echo 1)"
