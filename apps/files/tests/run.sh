#!/bin/bash
# Runs tests/pages.qml in a throw-away session: a nested KWin without its
# own window, a private D-Bus session bus and a private configuration, on
# a folder with test files.
#
#   apps/files/tests/run.sh [rebreeze-files of the test build] [folder for screenshots]
set -u
APP=${1:-${XDG_CACHE_HOME:-$HOME/.cache}/rebreeze/files-test-build/rebreeze-files}
# only a test build (cmake -DREBREEZE_TEST_HOOKS=ON, tools/build.sh) obeys
# the test switches; a normal or installed program ignores them
if ! "$APP" --has-test-hooks >/dev/null 2>&1; then
    echo "$APP is no test build (or missing): its test switches are compiled out. Use the test build, ~/.cache/rebreeze/files-test-build (tools/build.sh: rebreeze_test_build)." >&2
    exit 2
fi
SHOTS=${2:-}
HERE=$(cd "$(dirname "$0")" && pwd)
QML="$HERE/pages.qml"
TMP=$(mktemp -d)
# SAFETY: a private D-Bus session can start its own xdg-document-portal,
# which mounts a live view of the user's real files at
# $XDG_RUNTIME_DIR/doc; deleting through that view deletes the real files.
# A plain file "doc" keeps the portal from mounting there, and the clean-up
# never crosses into another file system (rm --one-file-system), after
# unmounting anything that got mounted anyway.
cleanup() {
    # services the private bus started (secret store, portals, …) stay
    # behind: end those with this test's runtime folder, nothing else
    for p in $(pgrep -u "$(id -u)"); do
        [ "$p" != $$ ] && (tr '\0' '\n' <"/proc/$p/environ") 2>/dev/null | grep -qxF "XDG_RUNTIME_DIR=$TMP/runtime" && kill "$p" 2>/dev/null
    done
    fusermount3 -u -z "$TMP/runtime/doc" 2>/dev/null
    rm -rf --one-file-system "$TMP"
    # only the folder made above (mktemp -d, nothing mounted below it)
    case "${TEST_HOME:-}" in /dev/shm/rebreeze-files-home.*) rm -rf --one-file-system "$TEST_HOME" ;; esac
}
trap cleanup EXIT
mkdir -p "$TMP/config" "$TMP/cache" "$TMP/state" "$TMP/runtime" "$TMP/data" "$TMP/home"
chmod 700 "$TMP/runtime"
: >"$TMP/runtime/doc"   # see SAFETY above
# a private runtime folder and bus: a test bus with the real runtime folder
# would start the document portal there and unmount the real one
export XDG_RUNTIME_DIR="$TMP/runtime"
unset DBUS_SESSION_BUS_ADDRESS
for f in kdeglobals; do
    [ -f "$HOME/.config/$f" ] && cp "$HOME/.config/$f" "$TMP/config/"
done
REAL_HOME=$HOME
# the home folder of the test: on another file system than the test folder
# ($TMP), as the real home is, or the "no trash" check would find a trash here
TEST_HOME=$(mktemp -d /dev/shm/rebreeze-files-home.XXXXXX 2>/dev/null) || TEST_HOME="$TMP/home"

# the translation from the build folder, if the app comes from there
MO="$(dirname "$APP")/rebreeze-files.mo"
if [ -f "$MO" ]; then
    mkdir -p "$TMP/data/locale/de/LC_MESSAGES"
    cp "$MO" "$TMP/data/locale/de/LC_MESSAGES/"
fi
# moving to the trash without KDE's question (the test cannot answer it)
printf '[Confirmations]\nConfirmTrash=false\n' >"$TMP/config/kiorc"
# files to rename many at once, next to the test folder
S="$TMP/Stapel"
mkdir -p "$S/ordner.v1"
for f in "foto a.jpg" "foto b.jpg" "foto c.jpg" "Urlaub 2.jpg" "bericht.tar.gz"; do : >"$S/$f"; done
echo eins >"$S/x 1.txt"; echo zwei >"$S/x 2.txt"
# the folder the test looks at
D="$TMP/Testordner"
mkdir -p "$D/Bilder" "$D/Projekte/alt" "$D/.versteckt"
for i in 1 2 10; do echo "Notiz $i" >"$D/notiz $i.txt"; done
printf 'x%.0s' {1..5000} >"$D/groß.bin"
echo '<html></html>' >"$D/seite.html"
touch -d '2024-01-01' "$D/notiz 1.txt"
# a picture for the preview
if command -v magick >/dev/null; then magick -size 640x400 gradient:'#3a7bd5-#00d2ff' "$D/Bilder/verlauf.png"; fi
# a desktop wallpaper of its own, for the see-through windows (Mica)
if command -v magick >/dev/null; then
    magick -size 1400x900 gradient:'#d53a7b-#3ad57b' "$TMP/wallpaper.png"
    printf '[Containments][1]\nlastScreen=0\nplugin=org.kde.plasma.folder\nwallpaperplugin=org.kde.image\n\n[Containments][1][Wallpaper][org.kde.image][General]\nImage=file://%s\n' \
        "$TMP/wallpaper.png" >"$TMP/config/plasma-org.kde.plasma.desktop-appletsrc"
fi

# set before the private bus starts: services it starts on demand must find
# the nested KWin. With the real session's WAYLAND_DISPLAY and a private
# runtime folder they abort, and every crash is reported to the real session
export WAYLAND_DISPLAY=rbtest-files QT_QPA_PLATFORM=wayland
ulimit -c 0
dbus-run-session -- bash -c '
    export XDG_CONFIG_HOME="$1/config" XDG_CACHE_HOME="$1/cache" XDG_STATE_HOME="$1/state"
    # own data home (places, trash), the real one still provides icon themes
    export XDG_DATA_HOME="$1/data" XDG_DATA_DIRS="$6/.local/share:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
    export XDG_CURRENT_DESKTOP=KDE
    # a home of its own: the start page and the screenshots show no real drives or folders
    export HOME="$7"
    kwin_wayland --virtual --width 1400 --height 900 --socket rbtest-files --no-lockscreen >"$1/kwin.log" 2>&1 &
    K=$!
    sleep 3
    QML_XHR_ALLOW_FILE_READ=1 LANGUAGE=${REBREEZE_TEST_LANGUAGE:-en} QT_FORCE_STDERR_LOGGING=1 WAYLAND_DISPLAY=rbtest-files QT_QPA_PLATFORM=wayland \
        REBREEZE_FILES_TEST="$2" REBREEZE_FILES_SHOTS="$4" REBREEZE_FILES_DIR="$5" timeout ${REBREEZE_TEST_TIMEOUT:-150} "$3" >"$1/app.log" 2>&1
    echo $? >"$1/status"
    # the services first, then KWin: else they abort, and every crash is
    # reported to the real session
    for p in $(pgrep -u "$(id -u)"); do
        [ "$p" = $$ ] || [ "$p" = "$K" ] && continue
        tr "\0" "\n" <"/proc/$p/environ" 2>/dev/null | grep -qxF "DBUS_SESSION_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS" && kill "$p" 2>/dev/null
    done
    sleep 1
    kill $K; sleep 1; kill -9 $K 2>/dev/null
' _ "$TMP" "$QML" "$APP" "$SHOTS" "$D" "$REAL_HOME" "$TEST_HOME" </dev/null >/dev/null 2>&1

grep -E "PASS|FAIL|RESULT|SHOT" "$TMP/app.log" | sed -E 's/^.*(PASS|FAIL|RESULT|SHOT)/\1/'
grep -E "qrc:|TypeError|ReferenceError|file:" "$TMP/app.log" | grep -v /usr/ | sort -u | head -30
[ -n "${REBREEZE_TEST_LOG:-}" ] && cp "$TMP/app.log" "$REBREEZE_TEST_LOG"
# the real document portal must still be mounted (see CLAUDE.md)
if ! findmnt /run/user/$(id -u)/doc 2>/dev/null | grep -q fuse.portal; then
    echo "FAIL the real document portal is not mounted any more"
    echo 1 >"$TMP/status"
fi
exit "$(cat "$TMP/status")"
