#!/bin/bash
# Runs the storage tests in a throw-away session: a private D-Bus session
# bus, a private runtime folder (with a plain file "doc", so no document
# portal can mount the user's files there), a test home with private
# configuration, cache and data folders (tests/fixture.sh fills it), a fake
# system root, fake mounts, and fake system tools that only write down
# what would be run (tests/fake-tool.sh, also in place of pkexec). The
# window test runs in a nested KWin without its own window.
#
#   apps/storage/tests/run.sh unit   [storagetest of the test build]
#   apps/storage/tests/run.sh window [rebreeze-storage of the test build] [folder for screenshots]
#
# Both must come from the test build (~/.cache/rebreeze/storage-test-build,
# cmake -DREBREEZE_TEST_HOOKS=ON): only it knows the fake root, the fake
# tools and the fake pkexec. A normal build would see the real system, so
# the script refuses it.
#
#   REBREEZE_TEST_SCHEME=light   the light colour scheme (default: dark)
#   REBREEZE_TEST_LANGUAGE=de    the German translation
set -u
MODE=${1:?unit or window}
TEST_BUILD=${XDG_CACHE_HOME:-$HOME/.cache}/rebreeze/storage-test-build
case $MODE in
    unit) APP=${2:-$TEST_BUILD/storagetest} ;;
    window) APP=${2:-$TEST_BUILD/rebreeze-storage} ;;
    *) echo "unit or window" >&2; exit 2 ;;
esac
# only a test build (cmake -DREBREEZE_TEST_HOOKS=ON, tools/build.sh) obeys
# the test switches; a normal or installed program ignores them and would
# clean the real system
if ! "$APP" --has-test-hooks >/dev/null 2>&1; then
    echo "$APP is no test build (or missing): its test switches are compiled out. Use the test build, ~/.cache/rebreeze/storage-test-build (tools/build.sh: rebreeze_test_build)." >&2
    exit 2
fi
SHOTS=${3:-}
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../../.." && pwd)
[ -n "$SHOTS" ] && mkdir -p "$SHOTS" && SHOTS=$(cd "$SHOTS" && pwd)

# short: some services cannot make sockets under long paths
TMP=$(mktemp -d /tmp/rbstore.XXXXXX)
mkdir -p "$TMP/runtime" "$TMP/bin"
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

bash "$HERE/fixture.sh" "$TMP"
# the fake tools: the only programs the app may run in test mode
for t in snapper btrfs flatpak journalctl dnf rpm podman docker coredumpctl rm pkexec; do
    ln -s "$HERE/fake-tool.sh" "$TMP/bin/$t"
done
H="$TMP/home"

if [ "$MODE" = window ]; then
    if [ "${REBREEZE_TEST_SCHEME:-dark}" = light ]; then
        cp "$REPO/colors/ReBreezeEisblauLight.colors" "$H/.config/kdeglobals"
    else
        cp "$REPO/colors/ReBreezeEisblau.colors" "$H/.config/kdeglobals"
    fi
    ICONS=$(sed -n '/^\[Icons\]/,/^\[/s/^Theme=//p' "$HOME/.config/kdeglobals" 2>/dev/null | head -1)
    printf '\n[Icons]\nTheme=%s\n' "${ICONS:-breeze}" >>"$H/.config/kdeglobals"
    printf '[Glass]\nTransparency=true\nBlur=true\n' >"$H/.config/rebreezerc"
    magick -size 1280x860 gradient:'#3a6ea5-#c06c84' "$TMP/wallpaper.png"
    printf '[Containments][1]\nactivityId=\nlastScreen=0\nplugin=org.kde.desktopcontainment\nwallpaperplugin=org.kde.image\n\n[Containments][1][Wallpaper][org.kde.image][General]\nImage=file://%s\n' \
        "$TMP/wallpaper.png" >"$H/.config/plasma-org.kde.plasma.desktop-appletsrc"
    # the translation from the build folder
    MO="$(dirname "$APP")/rebreeze-storage.mo"
    if [ -f "$MO" ]; then
        mkdir -p "$H/.local/share/locale/de/LC_MESSAGES"
        cp "$MO" "$H/.local/share/locale/de/LC_MESSAGES/"
    fi
fi

export XDG_RUNTIME_DIR="$TMP/runtime"
unset DBUS_SESSION_BUS_ADDRESS

dbus-run-session -- bash -c '
    T=$1; MODE=$2; APP=$3; QMLTEST=$4; SHOTS=$5
    export XDG_CONFIG_HOME="$T/home/.config" XDG_CACHE_HOME="$T/home/.cache" XDG_STATE_HOME="$T/home/.local/state"
    # own data home, the real one still provides icon themes
    export XDG_DATA_HOME="$T/home/.local/share" XDG_DATA_DIRS="$HOME/.local/share:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
    export XDG_CURRENT_DESKTOP=KDE
    export HOME="$T/home" USER=test LOGNAME=test
    export REBREEZE_STORAGE_TEST=1 REBREEZE_STORAGE_FAKEBIN="$T/bin" REBREEZE_STORAGE_ELEVATE="$T/bin/pkexec" \
        REBREEZE_STORAGE_ROOT="$T/root" REBREEZE_STORAGE_MOUNTS="$T/root/fake/mounts.json" \
        REBREEZE_STORAGE_FAKELOG="$T/fake.log" REBREEZE_STORAGE_NOTIFYLOG="$T/notify.log" STORAGE_TEST_DIR="$T"
    cd "$HOME"
    if [ "$MODE" = unit ]; then
        LANGUAGE=en LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8 QT_QPA_PLATFORM=offscreen timeout 300 "$APP" >"$T/app.log" 2>&1
        echo $? >"$T/status"
        exit
    fi
    kwin_wayland --virtual --width 1280 --height 860 --socket rbtest-storage --no-lockscreen >"$T/kwin.log" 2>&1 &
    K=$!
    sleep 3
    L=${REBREEZE_TEST_LANGUAGE:-en}; [ "$L" = de ] && LANG=de_DE.UTF-8 || LANG=en_US.UTF-8
    LANGUAGE=$L LANG=$LANG LC_ALL=$LANG QT_FORCE_STDERR_LOGGING=1 WAYLAND_DISPLAY=rbtest-storage QT_QPA_PLATFORM=wayland \
        REBREEZE_STORAGE_TEST_QML="$QMLTEST" REBREEZE_STORAGE_SHOTS="$SHOTS" timeout ${REBREEZE_TEST_TIMEOUT:-240} "$APP" >"$T/app.log" 2>&1
    echo $? >"$T/status"
    kill $K; sleep 1; kill -9 $K 2>/dev/null
' _ "$TMP" "$MODE" "$APP" "$HERE/pages.qml" "$SHOTS" </dev/null >/dev/null 2>&1

if [ "$MODE" = unit ]; then
    grep -E "^(PASS|FAIL|Totals)|Loc:|Actual|Expected|QFATAL" "$TMP/app.log"
else
    grep -E "PASS|FAIL|RESULT|SHOT" "$TMP/app.log" | sed -E 's/^.*(PASS|FAIL|RESULT|SHOT)/\1/'
    grep -E "qrc:|TypeError|ReferenceError|file:" "$TMP/app.log" | grep -v /usr/ | sort -u | head -30
fi
if [ -n "${REBREEZE_TEST_LOG:-}" ]; then
    cp "$TMP/app.log" "$REBREEZE_TEST_LOG"
    cp "$TMP/fake.log" "${REBREEZE_TEST_LOG%.log}.fake.log" 2>/dev/null
fi
status=$(cat "$TMP/status" 2>/dev/null || echo 1)
# nothing outside the test home was touched
if [ ! -f "$TMP/outside/precious.txt" ]; then
    echo "FAIL the file outside the test home is gone" >&2
    status=1
fi
# the user's real document portal must still be there
if [ -d "/run/user/$(id -u)/doc" ] && ! findmnt "/run/user/$(id -u)/doc" >/dev/null 2>&1; then
    echo "WARNING: the document portal at /run/user/$(id -u)/doc is not mounted any more" >&2
    status=1
fi
exit "$status"
