#!/bin/bash
# Runs the editor tests in a throw-away session: first the unit test of the
# core (ctest), then tests/pages.qml in the app's window – a nested KWin
# without its own window, a private D-Bus session bus, a private
# configuration, data, state, cache and runtime folder and a test home with
# made-up files (tests/makefiles.py).
#
#   apps/editor/tests/run.sh [rebreeze-editor of the test build] [folder for screenshots]
#
#   REBREEZE_TEST_SCHEME=light   the light colour scheme (default: dark)
#   REBREEZE_TEST_LANGUAGE=de    the German translation
#   REBREEZE_TEST_GLASS=on       see-through with Mica over a test wallpaper
#                                (default: a solid window)
#   REBREEZE_TEST_UNIT_ONLY=1    only the unit test, not the window
set -u
APP=${1:-${XDG_CACHE_HOME:-$HOME/.cache}/rebreeze/editor-test-build/rebreeze-editor}
# only a test build (cmake -DREBREEZE_TEST_HOOKS=ON, tools/build.sh) obeys
# the test switches; a normal or installed program ignores them
if ! "$APP" --has-test-hooks >/dev/null 2>&1; then
    echo "$APP is no test build (or missing): its test switches are compiled out. Use the test build, ~/.cache/rebreeze/editor-test-build (tools/build.sh: rebreeze_test_build)." >&2
    exit 2
fi
SHOTS=${2:-}
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../../.." && pwd)
QML="$HERE/pages.qml"
[ -n "$SHOTS" ] && mkdir -p "$SHOTS" && SHOTS=$(cd "$SHOTS" && pwd)

# a short path: KIO and other helpers fail with long socket paths
TMP=$(mktemp -d /tmp/rbed.XXXXXX)
mkdir -p "$TMP/config" "$TMP/cache" "$TMP/state" "$TMP/data" "$TMP/home" "$TMP/runtime"
chmod 700 "$TMP/runtime"
# a plain file where the document portal would mount the user's files
: >"$TMP/runtime/doc"
cleanup() {
    fusermount3 -u -z "$TMP/runtime/doc" 2>/dev/null
    # never through a mount: only if none is below the folder
    if findmnt -rn -o TARGET | grep -q "^$TMP"; then
        echo "a mount is still below $TMP – left in place" >&2
    else
        rm -rf --one-file-system "$TMP"
    fi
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
if [ "${REBREEZE_TEST_GLASS:-off}" = on ]; then
    printf '[Glass]\nTransparency=true\nBlur=true\n' >"$TMP/config/rebreezerc"
else
    printf '[Glass]\nTransparency=false\n' >"$TMP/config/rebreezerc"
fi
magick -size 1280x800 gradient:'#2a9d8f-#e76f51' "$TMP/wallpaper.png" 2>/dev/null
printf '[Containments][1]\nactivityId=\nlastScreen=0\nplugin=org.kde.desktopcontainment\nwallpaperplugin=org.kde.image\n\n[Containments][1][Wallpaper][org.kde.image][General]\nImage=file://%s\n' \
    "$TMP/wallpaper.png" >"$TMP/config/plasma-org.kde.plasma.desktop-appletsrc"
# a known font size, the tabs of last time not yet there
printf '[General]\nFontSize=10\n' >"$TMP/config/rebreeze-editorrc"
python3 -I "$HERE/makefiles.py" "$TMP/home" || exit 1
# the translation from the build folder, if the app comes from there
MO="$(dirname "$APP")/rebreeze-editor.mo"
if [ -f "$MO" ]; then
    mkdir -p "$TMP/data/locale/de/LC_MESSAGES"
    cp "$MO" "$TMP/data/locale/de/LC_MESSAGES/"
fi
UNIT="$(dirname "$APP")/editortest"
[ -x "$UNIT" ] || UNIT=

export XDG_RUNTIME_DIR="$TMP/runtime"
unset DBUS_SESSION_BUS_ADDRESS

dbus-run-session -- bash -c '
    export XDG_CONFIG_HOME="$1/config" XDG_CACHE_HOME="$1/cache" XDG_STATE_HOME="$1/state"
    # own data home, the real one still provides icon themes
    export XDG_DATA_HOME="$1/data" XDG_DATA_DIRS="$HOME/.local/share:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
    export XDG_CURRENT_DESKTOP=KDE
    export HOME="$1/home" USER=test LOGNAME=test
    cd "$HOME"
    L=${REBREEZE_TEST_LANGUAGE:-en}; [ "$L" = de ] && LANG=de_DE.UTF-8 || LANG=en_US.UTF-8
    if [ -n "$6" ]; then
        QT_QPA_PLATFORM=offscreen QT_FORCE_STDERR_LOGGING=1 timeout 120 "$6" >"$1/unit.log" 2>&1
        echo $? >"$1/unitstatus"
    fi
    [ -n "${REBREEZE_TEST_UNIT_ONLY:-}" ] && { echo 0 >"$1/status"; exit 0; }
    kwin_wayland --virtual --width 1400 --height 900 --socket rbtest-edit --no-lockscreen >"$1/kwin.log" 2>&1 &
    K=$!
    sleep 3
    LANGUAGE=$L LANG=$LANG QT_FORCE_STDERR_LOGGING=1 WAYLAND_DISPLAY=rbtest-edit QT_QPA_PLATFORM=wayland \
        REBREEZE_EDITOR_TEST="$2" REBREEZE_EDITOR_SHOTS="$4" REBREEZE_TEST_HOME="$1/home" \
        timeout ${REBREEZE_TEST_TIMEOUT:-240} "$3" >"$1/app.log" 2>&1
    echo $? >"$1/status"
    kill $K; sleep 1; kill -9 $K 2>/dev/null
' _ "$TMP" "$QML" "$APP" "$SHOTS" "" "$UNIT" </dev/null >/dev/null 2>&1

STATUS=0
if [ -n "$UNIT" ]; then
    grep -E "^(PASS|FAIL|Totals)" "$TMP/unit.log" | sed 's/^/unit: /'
    grep -E "^   Loc|^   Actual|^   Expected" "$TMP/unit.log" | head -20
    [ "$(cat "$TMP/unitstatus" 2>/dev/null || echo 1)" = 0 ] || STATUS=1
fi
grep -E "PASS|FAIL|RESULT|SHOT|TIME" "$TMP/app.log" | sed -E 's/^.*(PASS|FAIL|RESULT|SHOT|TIME)/\1/'
grep -E "qrc:|TypeError|ReferenceError|file:" "$TMP/app.log" | grep -v /usr/ | sort -u | head -30
[ -n "${REBREEZE_TEST_LOG:-}" ] && cp "$TMP/app.log" "$REBREEZE_TEST_LOG"
APPSTATUS=$(cat "$TMP/status" 2>/dev/null || echo 1)
[ "$APPSTATUS" = 0 ] || STATUS=1
exit $STATUS
