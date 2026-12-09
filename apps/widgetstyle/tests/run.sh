#!/bin/bash
# Runs the widget style test (rebreeze-widgetstyle-test) in a throw-away
# session: a nested KWin without its own window, a private D-Bus session
# bus, a private configuration, data, cache and runtime folder and a test
# home, so the real settings and files are not touched. The style comes
# from the build folder (QT_PLUGIN_PATH), the colour schemes from colors/;
# kdeglobals of the test says widgetStyle=ReBreeze.
#
#   apps/widgetstyle/tests/run.sh [build folder] [folder for screenshots]
#
# REBREEZE_TEST_SCHEMES="ReBreezePetrol:petrol …"  other colour schemes
# REBREEZE_BASE_STYLE=Klassy                       another style below ReBreeze
# REBREEZE_TEST_WRAPPER="gdb -batch -ex run -ex bt --args"   for a crash
set -u
BUILD=${1:-${XDG_CACHE_HOME:-$HOME/.cache}/rebreeze/widgetstyle-build}
SHOTS=${2:-}
HERE=$(cd "$(dirname "$0")" && pwd)
COLORS="$HERE/../../../colors"
APP="$BUILD/rebreeze-widgetstyle-test"
[ -x "$APP" ] || { echo "not built: $APP (./widgetstyle.sh build)" >&2; exit 1; }
[ -n "$SHOTS" ] && mkdir -p "$SHOTS"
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
mkdir -p "$TMP/config" "$TMP/data" "$TMP/cache" "$TMP/state" "$TMP/runtime" "$TMP/home/test/Documents"
chmod 700 "$TMP/runtime"
: >"$TMP/runtime/doc"   # see SAFETY above
# test files for the file dialog (never the user's own)
touch "$TMP/home/test/Documents/Holiday photo.jpg" "$TMP/home/test/Documents/Notes.txt"

export XDG_RUNTIME_DIR="$TMP/runtime"
unset DBUS_SESSION_BUS_ADDRESS

# set before the private bus starts: services it starts on demand must find
# the nested KWin
export WAYLAND_DISPLAY=rbtest-ws QT_QPA_PLATFORM=wayland
ulimit -c 0
STATUS=0
for scheme in ${REBREEZE_TEST_SCHEMES:-ReBreezeEisblau:dark ReBreezeEisblauLight:light ReBreezeBernsteinLight:amber-light}; do
    file=${scheme%%:*} variant=${scheme##*:}
    { cat "$COLORS/$file.colors"
      printf '\n[General]\nColorScheme=%s\n\n[KDE]\nwidgetStyle=ReBreeze\n\n[Icons]\nTheme=breeze\n' "$file"
    } >"$TMP/config/kdeglobals"
    : >"$TMP/app.log"
    dbus-run-session -- bash -c '
        export XDG_CONFIG_HOME="$1/config" XDG_DATA_HOME="$1/data" XDG_CACHE_HOME="$1/cache" XDG_STATE_HOME="$1/state"
        export XDG_CURRENT_DESKTOP=KDE KDE_FULL_SESSION=true
        kwin_wayland --virtual --width 1280 --height 800 --socket rbtest-ws --no-lockscreen >"$1/kwin.log" 2>&1 &
        K=$!
        sleep 3
        HOME="$1/home/test" REBREEZE_TEST_FILES="$1/home/test/Documents" \
            QT_PLUGIN_PATH="$2/plugins" QT_QPA_PLATFORMTHEME=kde QT_FORCE_STDERR_LOGGING=1 LANGUAGE=en \
            WAYLAND_DISPLAY=rbtest-ws QT_QPA_PLATFORM=wayland \
            timeout ${REBREEZE_TEST_TIMEOUT:-90} $REBREEZE_TEST_WRAPPER "$2/rebreeze-widgetstyle-test" "$3" "$4" >"$1/app.log" 2>&1
        echo $? >"$1/status"
        # the services first, then KWin
        for p in $(pgrep -u "$(id -u)"); do
            [ "$p" = $$ ] || [ "$p" = "$K" ] && continue
            tr "\0" "\n" <"/proc/$p/environ" 2>/dev/null | grep -qxF "DBUS_SESSION_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS" && kill "$p" 2>/dev/null
        done
        sleep 1
        kill $K; sleep 1; kill -9 $K 2>/dev/null
    ' _ "$TMP" "$BUILD" "$SHOTS" "$variant" </dev/null >/dev/null 2>&1
    grep -E "^(PASS|FAIL|RESULT|SHOT|SKIP)" "$TMP/app.log"
    grep -iE "warning|critical|error" "$TMP/app.log" | grep -v -E "^(PASS|FAIL)" | sort -u | head -10
    # ended early (crash, time-out): the end of its output
    grep -q "^RESULT" "$TMP/app.log" || { echo "FAIL $variant ended early (status $(cat "$TMP/status" 2>/dev/null)):"; tail -15 "$TMP/app.log"; }
    [ "$(cat "$TMP/status" 2>/dev/null)" = 0 ] || STATUS=1
done
exit $STATUS
