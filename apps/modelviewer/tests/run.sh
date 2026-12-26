#!/bin/bash
# Runs tests/pages.qml in a throw-away session: a nested KWin without its
# own window, a private D-Bus session bus, a private configuration, data,
# cache and runtime folder, and test models the test writes itself
# (tests/makemodels.py) – no file of the user is opened or changed.
#
#   apps/modelviewer/tests/run.sh [rebreeze-modelviewer of the test build] [folder for screenshots]
#
# REBREEZE_TEST_SCHEME=light|dark picks the colour scheme (default dark),
# REBREEZE_TEST_LANGUAGE=de runs it in German (the built translation),
# REBREEZE_TEST_GLASS=1 keeps the see-through windows (with a wallpaper of
# its own).
set -u
APP=${1:-${XDG_CACHE_HOME:-$HOME/.cache}/rebreeze/modelviewer-test-build/rebreeze-modelviewer}
# only a test build (cmake -DREBREEZE_TEST_HOOKS=ON, tools/build.sh) obeys
# the test switches; a normal or installed program ignores them
if ! "$APP" --has-test-hooks >/dev/null 2>&1; then
    echo "$APP is no test build (or missing): its test switches are compiled out. Use the test build, ~/.cache/rebreeze/modelviewer-test-build (tools/build.sh: rebreeze_test_build)." >&2
    exit 2
fi
SHOTS=${2:-}
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../../.." && pwd)
QML="$HERE/${REBREEZE_TEST_QML:-pages.qml}"
mkdir -p "$HOME/.cache/rebreeze"
TMP=$(mktemp -d -p "$HOME/.cache/rebreeze" modelviewer-test.XXXXXX)
# the runtime folder short, in /tmp: sockets need a short path
RUN=$(mktemp -d /tmp/rbmv.XXXXXX)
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
        [ "$p" != $$ ] && (tr '\0' '\n' <"/proc/$p/environ") 2>/dev/null | grep -qxF "XDG_RUNTIME_DIR=$RUN/runtime" && kill "$p" 2>/dev/null
    done
    fusermount3 -u -z "$RUN/runtime/doc" 2>/dev/null
    for d in "$TMP" "$RUN"; do
        if findmnt -rn -o TARGET | grep -qF "$d"; then
            echo "a mount is still below $d – left in place" >&2
        else
            rm -rf --one-file-system "$d"
        fi
    done
}
trap cleanup EXIT
mkdir -p "$TMP/config" "$TMP/cache" "$TMP/state" "$TMP/data" "$TMP/models" "$TMP/pictures" "$RUN/runtime"
chmod 700 "$RUN/runtime"
: >"$RUN/runtime/doc"   # see SAFETY above
# the test models
python3 -I "$HERE/makemodels.py" "$TMP/models" || exit 1
# screenshots of the view go to a test Pictures folder
printf 'XDG_PICTURES_DIR="%s"\n' "$TMP/pictures" >"$TMP/config/user-dirs.dirs"
# a colour scheme of this repository, not the user's settings
case "${REBREEZE_TEST_SCHEME:-dark}" in
    light) cp "$REPO/colors/ReBreezeEisblauLight.colors" "$TMP/config/kdeglobals" ;;
    *)     cp "$REPO/colors/ReBreezeEisblau.colors" "$TMP/config/kdeglobals" ;;
esac
# the German translation as built, in the private data folder
if [ "${REBREEZE_TEST_LANGUAGE:-en}" = de ]; then
    MO="$(dirname "$APP")/rebreeze-modelviewer.mo"
    mkdir -p "$TMP/data/locale/de/LC_MESSAGES"
    [ -f "$MO" ] && cp "$MO" "$TMP/data/locale/de/LC_MESSAGES/"
fi
# solid windows: a see-through window has no wallpaper behind it in the
# screenshots (REBREEZE_TEST_GLASS=1 keeps the glass)
if [ -z "${REBREEZE_TEST_GLASS:-}" ]; then
    printf '[Glass]\nTransparency=false\n' >"$TMP/config/rebreezerc"
else
    python3 -I - "$TMP/wallpaper.png" <<'PY'
import struct, sys, zlib
w, h = 640, 400
rows = b"".join(b"\0" + bytes(c for x in range(w) for c in (40 + x * 200 // w, 60 + y * 150 // h, 160)) for y in range(h))
def chunk(t, d): return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d))
open(sys.argv[1], "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 2, 0, 0, 0))
                               + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))
PY
    printf '[Containments][1]\nactivityId=\nlastScreen=0\nplugin=org.kde.plasma.folder\nwallpaperplugin=org.kde.image\n\n[Containments][1][Wallpaper][org.kde.image][General]\nImage=file://%s\n' \
        "$TMP/wallpaper.png" >"$TMP/config/plasma-org.kde.plasma.desktop-appletsrc"
fi

export XDG_RUNTIME_DIR="$RUN/runtime"
unset DBUS_SESSION_BUS_ADDRESS

# set before the private bus starts: services it starts on demand must find
# the nested KWin
export WAYLAND_DISPLAY=rbtest-mv QT_QPA_PLATFORM=wayland
ulimit -c 0
dbus-run-session -- bash -c '
    export XDG_CONFIG_HOME="$1/config" XDG_CACHE_HOME="$1/cache" XDG_STATE_HOME="$1/state" XDG_DATA_HOME="$1/data"
    export XDG_CURRENT_DESKTOP=KDE
    # a test home; the real one still provides the icon themes
    export XDG_DATA_DIRS="$HOME/.local/share:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
    mkdir -p "$1/home"; export HOME="$1/home"
    kwin_wayland --virtual --width 1280 --height 800 --socket rbtest-mv --no-lockscreen >"$1/kwin.log" 2>&1 &
    K=$!
    sleep 3
    LANGUAGE=${REBREEZE_TEST_LANGUAGE:-en} QT_FORCE_STDERR_LOGGING=1 WAYLAND_DISPLAY=rbtest-mv QT_QPA_PLATFORM=wayland \
        REBREEZE_MODELVIEWER_TEST="$2" REBREEZE_MODELVIEWER_SHOTS="$4" REBREEZE_MODELVIEWER_MODELS="$1/models" \
        timeout ${REBREEZE_TEST_TIMEOUT:-150} "$3" >"$1/app.log" 2>&1
    echo $? >"$1/status"
    for p in $(pgrep -u "$(id -u)"); do
        [ "$p" = $$ ] || [ "$p" = "$K" ] && continue
        tr "\0" "\n" <"/proc/$p/environ" 2>/dev/null | grep -qxF "DBUS_SESSION_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS" && kill "$p" 2>/dev/null
    done
    sleep 1
    kill $K; sleep 1; kill -9 $K 2>/dev/null
' _ "$TMP" "$QML" "$APP" "$SHOTS" </dev/null >/dev/null 2>&1

grep -E "PASS|FAIL|RESULT|SHOT" "$TMP/app.log" | sed -E 's/^.*(PASS|FAIL|RESULT|SHOT)/\1/'
grep -E "qrc:|TypeError|ReferenceError|file:" "$TMP/app.log" | grep -v /usr/ | sort -u | head -20
[ -n "${REBREEZE_TEST_KEEPLOG:-}" ] && cp "$TMP/app.log" "$REBREEZE_TEST_KEEPLOG"
# the user's real document portal must still be there
if [ -d "/run/user/$(id -u)/doc" ] && ! findmnt "/run/user/$(id -u)/doc" >/dev/null 2>&1; then
    echo "WARNING: the document portal at /run/user/$(id -u)/doc is not mounted any more" >&2
fi
exit "$(cat "$TMP/status")"
