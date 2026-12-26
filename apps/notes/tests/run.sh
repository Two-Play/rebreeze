#!/bin/bash
# Runs tests/windows.qml in a throw-away session: a nested KWin without its
# own window, a private D-Bus session bus, a private configuration, data
# and runtime folder (with a plain file "doc", so no document portal can
# mount the user's files there), and a test home. The notes are test notes
# in the private data folder, KNotes' data a fake copy there.
#
# The program runs twice in the same session (phase 1 and 2): the second
# run checks what the first left (text, colours, places and sizes).
#
#   apps/notes/tests/run.sh [rebreeze-notes of the test build] [folder for screenshots]
#
#   REBREEZE_TEST_SCHEME=light   the light colour scheme (default: dark)
#   REBREEZE_TEST_LANGUAGE=de    the German translation
#   REBREEZE_TEST_GLASS=off      a solid overview (default: see-through)
set -u
APP=${1:-${XDG_CACHE_HOME:-$HOME/.cache}/rebreeze/notes-test-build/rebreeze-notes}
# only a test build (cmake -DREBREEZE_TEST_HOOKS=ON, tools/build.sh) obeys
# the test switches; a normal or installed program ignores them
if ! "$APP" --has-test-hooks >/dev/null 2>&1; then
    echo "$APP is no test build (or missing): its test switches are compiled out. Use the test build, ~/.cache/rebreeze/notes-test-build (tools/build.sh: rebreeze_test_build)." >&2
    exit 2
fi
SHOTS=${2:-}
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../../.." && pwd)
QML="$HERE/windows.qml"
[ -n "$SHOTS" ] && mkdir -p "$SHOTS" && SHOTS=$(cd "$SHOTS" && pwd)

# short: some services cannot make sockets under long paths
TMP=$(mktemp -d /tmp/rbnotes.XXXXXX)
mkdir -p "$TMP/config" "$TMP/cache" "$TMP/state" "$TMP/data" "$TMP/home" "$TMP/runtime"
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
    rm -rf --one-file-system "$TMP"
}
trap cleanup EXIT

if [ "${REBREEZE_TEST_SCHEME:-dark}" = light ]; then
    cp "$REPO/colors/ReBreezeEisblauLight.colors" "$TMP/config/kdeglobals"
else
    cp "$REPO/colors/ReBreezeEisblau.colors" "$TMP/config/kdeglobals"
fi
ICONS=$(sed -n '/^\[Icons\]/,/^\[/s/^Theme=//p' "$HOME/.config/kdeglobals" 2>/dev/null | head -1)
printf '\n[Icons]\nTheme=%s\n' "${ICONS:-breeze}" >>"$TMP/config/kdeglobals"
if [ "${REBREEZE_TEST_GLASS:-on}" = on ]; then
    printf '[Glass]\nTransparency=true\nBlur=true\n' >"$TMP/config/rebreezerc"
else
    printf '[Glass]\nTransparency=false\n' >"$TMP/config/rebreezerc"
fi
magick -size 1280x800 gradient:'#3a6ea5-#c06c84' "$TMP/wallpaper.png"
printf '[Containments][1]\nactivityId=\nlastScreen=0\nplugin=org.kde.desktopcontainment\nwallpaperplugin=org.kde.image\n\n[Containments][1][Wallpaper][org.kde.image][General]\nImage=file://%s\n' \
    "$TMP/wallpaper.png" >"$TMP/config/plasma-org.kde.plasma.desktop-appletsrc"
# a fake KNotes note (Akonadi's mail folder) in the private data folder
mkdir -p "$TMP/data/notes/fake/cur"
printf 'Subject: Old note\nContent-Type: text/plain; charset="utf-8"\n\nFrom the earlier app\n' >"$TMP/data/notes/fake/cur/1.mail"
MO="$(dirname "$APP")/rebreeze-notes.mo"
if [ -f "$MO" ]; then
    mkdir -p "$TMP/data/locale/de/LC_MESSAGES"
    cp "$MO" "$TMP/data/locale/de/LC_MESSAGES/"
fi

export XDG_RUNTIME_DIR="$TMP/runtime"
unset DBUS_SESSION_BUS_ADDRESS

dbus-run-session -- bash -c '
    export XDG_CONFIG_HOME="$1/config" XDG_CACHE_HOME="$1/cache" XDG_STATE_HOME="$1/state"
    export XDG_DATA_HOME="$1/data" XDG_DATA_DIRS="$HOME/.local/share:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
    export XDG_CURRENT_DESKTOP=KDE
    export HOME="$1/home" USER=test LOGNAME=test
    cd "$HOME"
    # messages and errors of the KWin scripts in kwin.log
    QT_FORCE_STDERR_LOGGING=1 QT_LOGGING_RULES="kwin_scripting=true;js=true;qml=true" kwin_wayland --virtual --width 1280 --height 800 --socket rbtest-notes --no-lockscreen >"$1/kwin.log" 2>&1 &
    K=$!
    sleep 3
    L=${REBREEZE_TEST_LANGUAGE:-en}; [ "$L" = de ] && LANG=de_DE.UTF-8 || LANG=en_US.UTF-8
    status=0
    for phase in 1 2; do
        LANGUAGE=$L LANG=$LANG LC_ALL=$LANG QT_FORCE_STDERR_LOGGING=1 WAYLAND_DISPLAY=rbtest-notes QT_QPA_PLATFORM=wayland \
            REBREEZE_TEST_PHASE=$phase REBREEZE_NOTES_TEST="$2" REBREEZE_NOTES_SHOTS="$4" \
            timeout ${REBREEZE_TEST_TIMEOUT:-180} "$3" >>"$1/app.log" 2>&1 || status=1
        sleep 1
    done
    echo $status >"$1/status"
    kill $K; sleep 1; kill -9 $K 2>/dev/null
' _ "$TMP" "$QML" "$APP" "$SHOTS" </dev/null >/dev/null 2>&1

grep -E "PASS|FAIL|RESULT|SHOT" "$TMP/app.log" | sed -E 's/^.*(PASS|FAIL|RESULT|SHOT)/\1/'
grep -E "qrc:|TypeError|ReferenceError|file:" "$TMP/app.log" | grep -v /usr/ | sort -u | head -30
if [ -n "${REBREEZE_TEST_LOG:-}" ]; then
    cp "$TMP/app.log" "$REBREEZE_TEST_LOG"
    cp "$TMP/kwin.log" "${REBREEZE_TEST_LOG%.log}.kwin.log"
fi
# the user's real document portal must still be there
if [ -d "/run/user/$(id -u)/doc" ] && ! findmnt "/run/user/$(id -u)/doc" >/dev/null 2>&1; then
    echo "WARNING: the document portal at /run/user/$(id -u)/doc is not mounted any more" >&2
fi
exit "$(cat "$TMP/status" 2>/dev/null || echo 1)"
