#!/bin/bash
# Runs tests/pages.qml in a throw-away session: a nested KWin without its
# own window, a private D-Bus session bus and a private configuration, on
# a folder with test files.
#
#   apps/files/tests/run.sh [path to rebreeze-files] [folder for screenshots]
set -u
APP=${1:-$HOME/.local/bin/rebreeze-files}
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
    fusermount3 -u -z "$TMP/runtime/doc" 2>/dev/null
    rm -rf --one-file-system "$TMP"
}
trap cleanup EXIT
mkdir -p "$TMP/config" "$TMP/cache" "$TMP/state" "$TMP/runtime" "$TMP/data"
chmod 700 "$TMP/runtime"
: >"$TMP/runtime/doc"   # see SAFETY above
# a private runtime folder and bus: a test bus with the real runtime folder
# would start the document portal there and unmount the real one
export XDG_RUNTIME_DIR="$TMP/runtime"
unset DBUS_SESSION_BUS_ADDRESS
for f in kdeglobals; do
    [ -f "$HOME/.config/$f" ] && cp "$HOME/.config/$f" "$TMP/config/"
done
# the translation from the build folder, if the app comes from there
MO="$(dirname "$APP")/rebreeze-files.mo"
if [ -f "$MO" ]; then
    mkdir -p "$TMP/data/locale/de/LC_MESSAGES"
    cp "$MO" "$TMP/data/locale/de/LC_MESSAGES/"
fi
# the folder the test looks at
D="$TMP/Testordner"
mkdir -p "$D/Bilder" "$D/Projekte/alt" "$D/.versteckt"
for i in 1 2 10; do echo "Notiz $i" >"$D/notiz $i.txt"; done
printf 'x%.0s' {1..5000} >"$D/groß.bin"
echo '<html></html>' >"$D/seite.html"
touch -d '2024-01-01' "$D/notiz 1.txt"
# a picture for the preview
if command -v magick >/dev/null; then magick -size 640x400 gradient:'#3a7bd5-#00d2ff' "$D/Bilder/verlauf.png"; fi

dbus-run-session -- bash -c '
    export XDG_CONFIG_HOME="$1/config" XDG_CACHE_HOME="$1/cache" XDG_STATE_HOME="$1/state"
    # own data home (places, trash), the real one still provides icon themes
    export XDG_DATA_HOME="$1/data" XDG_DATA_DIRS="$HOME/.local/share:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
    export XDG_CURRENT_DESKTOP=KDE
    kwin_wayland --virtual --width 1400 --height 900 --socket rbtest-files --no-lockscreen >"$1/kwin.log" 2>&1 &
    K=$!
    sleep 3
    LANGUAGE=${REBREEZE_TEST_LANGUAGE:-en} QT_FORCE_STDERR_LOGGING=1 WAYLAND_DISPLAY=rbtest-files QT_QPA_PLATFORM=wayland \
        REBREEZE_FILES_TEST="$2" REBREEZE_FILES_SHOTS="$4" REBREEZE_FILES_DIR="$5" timeout ${REBREEZE_TEST_TIMEOUT:-90} "$3" >"$1/app.log" 2>&1
    echo $? >"$1/status"
    kill $K; sleep 1; kill -9 $K 2>/dev/null
' _ "$TMP" "$QML" "$APP" "$SHOTS" "$D" </dev/null >/dev/null 2>&1

grep -E "PASS|FAIL|RESULT|SHOT" "$TMP/app.log" | sed -E 's/^.*(PASS|FAIL|RESULT|SHOT)/\1/'
grep -E "qrc:|TypeError|ReferenceError|file:" "$TMP/app.log" | grep -v /usr/ | sort -u | head -30
[ -n "${REBREEZE_TEST_LOG:-}" ] && cp "$TMP/app.log" "$REBREEZE_TEST_LOG"
exit "$(cat "$TMP/status")"
