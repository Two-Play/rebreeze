#!/bin/bash
# Runs tests/pages.qml in a throw-away session, on a test clock and with
# test calendars: a nested KWin without its own window, a private D-Bus
# session bus, a private configuration, data and runtime folder (with a
# plain file "doc", so no document portal can mount the user's files
# there), a test home and the time zone of Berlin. Afterwards it asks the
# program for the events of a day, as the date applet in the panel does.
#
#   apps/calendar/tests/run.sh [rebreeze-calendar of the test build] [folder for screenshots]
#
#   REBREEZE_TEST_SCHEME=light   the light colour scheme (default: dark)
#   REBREEZE_TEST_LANGUAGE=de    the German translation
#   REBREEZE_TEST_GLASS=off      a solid window (default: see-through with
#                                Mica over a test wallpaper)
set -u
APP=${1:-${XDG_CACHE_HOME:-$HOME/.cache}/rebreeze/calendar-test-build/rebreeze-calendar}
# only a test build (cmake -DREBREEZE_TEST_HOOKS=ON, tools/build.sh) obeys
# the test switches; a normal or installed program ignores them
if ! "$APP" --has-test-hooks >/dev/null 2>&1; then
    echo "$APP is no test build (or missing): its test switches are compiled out. Use the test build, ~/.cache/rebreeze/calendar-test-build (tools/build.sh: rebreeze_test_build)." >&2
    exit 2
fi
SHOTS=${2:-}
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../../.." && pwd)
QML="$HERE/pages.qml"
[ -n "$SHOTS" ] && mkdir -p "$SHOTS" && SHOTS=$(cd "$SHOTS" && pwd)

# short: some services cannot make sockets under long paths
TMP=$(mktemp -d /tmp/rbcal.XXXXXX)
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

# the colours of a ReBreeze scheme, the icon theme of the user
if [ "${REBREEZE_TEST_SCHEME:-dark}" = light ]; then
    cp "$REPO/colors/ReBreezeEisblauLight.colors" "$TMP/config/kdeglobals"
else
    cp "$REPO/colors/ReBreezeEisblau.colors" "$TMP/config/kdeglobals"
fi
ICONS=$(sed -n '/^\[Icons\]/,/^\[/s/^Theme=//p' "$HOME/.config/kdeglobals" 2>/dev/null | head -1)
printf '\n[Icons]\nTheme=%s\n' "${ICONS:-breeze}" >>"$TMP/config/kdeglobals"
# see-through unless asked (the shared ReBreeze glass setting), over a
# test wallpaper where Plasma names it: the window draws it blurred (Mica)
if [ "${REBREEZE_TEST_GLASS:-on}" = on ]; then
    printf '[Glass]\nTransparency=true\nBlur=true\n' >"$TMP/config/rebreezerc"
else
    printf '[Glass]\nTransparency=false\n' >"$TMP/config/rebreezerc"
fi
magick -size 1280x800 gradient:'#3a6ea5-#c06c84' "$TMP/wallpaper.png"
printf '[Containments][1]\nactivityId=\nlastScreen=0\nplugin=org.kde.desktopcontainment\nwallpaperplugin=org.kde.image\n\n[Containments][1][Wallpaper][org.kde.image][General]\nImage=file://%s\n' \
    "$TMP/wallpaper.png" >"$TMP/config/plasma-org.kde.plasma.desktop-appletsrc"
# the translation from the build folder, if the app comes from there
MO="$(dirname "$APP")/rebreeze-calendar.mo"
if [ -f "$MO" ]; then
    mkdir -p "$TMP/data/locale/de/LC_MESSAGES"
    cp "$MO" "$TMP/data/locale/de/LC_MESSAGES/"
fi

export XDG_RUNTIME_DIR="$TMP/runtime"
unset DBUS_SESSION_BUS_ADDRESS

dbus-run-session -- bash -c '
    export XDG_CONFIG_HOME="$1/config" XDG_CACHE_HOME="$1/cache" XDG_STATE_HOME="$1/state"
    # own data home, the real one still provides icon themes
    export XDG_DATA_HOME="$1/data" XDG_DATA_DIRS="$HOME/.local/share:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
    export XDG_CURRENT_DESKTOP=KDE
    export HOME="$1/home" USER=test LOGNAME=test
    cd "$HOME"
    kwin_wayland --virtual --width 1280 --height 800 --socket rbtest-calendar --no-lockscreen >"$1/kwin.log" 2>&1 &
    K=$!
    sleep 3
    L=${REBREEZE_TEST_LANGUAGE:-en}; [ "$L" = de ] && LANG=de_DE.UTF-8 || LANG=en_US.UTF-8
    export TZ=Europe/Berlin
    LANGUAGE=$L LANG=$LANG LC_ALL=$LANG QT_FORCE_STDERR_LOGGING=1 WAYLAND_DISPLAY=rbtest-calendar QT_QPA_PLATFORM=wayland \
        REBREEZE_CALENDAR_TEST="$2" REBREEZE_CALENDAR_SHOTS="$4" timeout ${REBREEZE_TEST_TIMEOUT:-180} "$3" --date 2027-02-14 >"$1/app.log" 2>&1
    echo $? >"$1/status"
    # what the date applet asks: the events of some days, as JSON, without a window
    LANG=en_US.UTF-8 timeout 20 "$3" --events 2026-12-24 2026-12-25 >"$1/events.json" 2>"$1/events.log"
    echo $? >"$1/events.status"
    kill $K; sleep 1; kill -9 $K 2>/dev/null
' _ "$TMP" "$QML" "$APP" "$SHOTS" </dev/null >/dev/null 2>&1

grep -E "PASS|FAIL|RESULT|SHOT" "$TMP/app.log" | sed -E 's/^.*(PASS|FAIL|RESULT|SHOT)/\1/'
grep -E "qrc:|TypeError|ReferenceError|file:" "$TMP/app.log" | grep -v /usr/ | sort -u | head -30
[ -n "${REBREEZE_TEST_LOG:-}" ] && cp "$TMP/app.log" "$REBREEZE_TEST_LOG"
status=$(cat "$TMP/status" 2>/dev/null || echo 1)
if [ "$(cat "$TMP/events.status" 2>/dev/null)" = 0 ] && python3 - "$TMP/events.json" <<'PY'
import json, sys
events = json.load(open(sys.argv[1]))
titles = [e["title"] for e in events]
dentist = next(e for e in events if e["title"] == "Dentist")
assert dentist["start"].startswith("2026-12-24T14:00") and not dentist["allDay"] and dentist["color"].startswith("#"), dentist
assert any(e["title"] == "Trip" and e["allDay"] for e in events), titles
assert all(set(e) == {"title", "location", "start", "end", "allDay", "color"} for e in events), events[0]
PY
then
    echo "PASS --events lists the day for the date applet"
else
    echo "FAIL --events lists the day for the date applet: $(head -c 300 "$TMP/events.json" "$TMP/events.log" 2>/dev/null | tr '\n' ' ')"
    status=1
fi
# the user's real document portal must still be there
if [ -d "/run/user/$(id -u)/doc" ] && ! findmnt "/run/user/$(id -u)/doc" >/dev/null 2>&1; then
    echo "WARNING: the document portal at /run/user/$(id -u)/doc is not mounted any more" >&2
fi
exit "$status"
