#!/bin/bash
# Runs tests/pages.qml in a throw-away session: a nested KWin without its
# own window, a private D-Bus session bus, configuration and cache (so the
# catalogue is read fresh) and a private runtime folder: services the test
# bus starts (the document portal, …) must not mount over or unmount
# anything in the real /run/user/<uid>. Nothing is installed or removed.
# The system bus is a private one too, with a made-up PackageKit (and
# NetworkManager's metered flag) from tests/fake-packagekit.py: the system
# updates the store finds are made up, the real PackageKit is never asked.
#
#   apps/store/tests/run.sh [rebreeze-store of the test build] [folder for screenshots]
#   REBREEZE_TEST_SCHEME=dark|light   a ReBreeze colour scheme (default dark)
#   REBREEZE_TEST_LANGUAGE=de         German, with the translation of the build
set -u
APP=${1:-${XDG_CACHE_HOME:-$HOME/.cache}/rebreeze/store-test-build/rebreeze-store}
# only a test build (cmake -DREBREEZE_TEST_HOOKS=ON, tools/build.sh) obeys
# the test switches; a normal or installed program ignores them
if ! "$APP" --has-test-hooks >/dev/null 2>&1; then
    echo "$APP is no test build (or missing): its test switches are compiled out. Use the test build, ~/.cache/rebreeze/store-test-build (tools/build.sh: rebreeze_test_build)." >&2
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
    kill ${FAKEPK:-} "$(cat "$TMP/sysbus.pid" 2>/dev/null)" 2>/dev/null
    rm -rf --one-file-system "$TMP"
}
trap cleanup EXIT
mkdir -p "$TMP/config" "$TMP/cache" "$TMP/state" "$TMP/runtime"
chmod 700 "$TMP/runtime"
: >"$TMP/runtime/doc"   # see SAFETY above
# set before the private bus starts, so everything it starts inherits it
export XDG_RUNTIME_DIR="$TMP/runtime"
mkdir -p "$TMP/data"
export XDG_CONFIG_HOME="$TMP/config" XDG_CACHE_HOME="$TMP/cache" XDG_STATE_HOME="$TMP/state" XDG_DATA_HOME="$TMP/data"
export XDG_CURRENT_DESKTOP=KDE
# the store only reads the Flatpaks of the user (to show them): flatpak finds the user's
# installation by this, not through the private XDG_DATA_HOME
export FLATPAK_USER_DIR="$HOME/.local/share/flatpak"
unset DBUS_SESSION_BUS_ADDRESS
REPO=$(cd "$HERE/../../.." && pwd)
case "${REBREEZE_TEST_SCHEME:-}" in
    light) cp "$REPO/colors/ReBreezePetrolLight.colors" "$TMP/config/kdeglobals" ;;
    dark)  cp "$REPO/colors/ReBreezePetrol.colors" "$TMP/config/kdeglobals" ;;
    *)     cp "$REPO/colors/ReBreezePetrol.colors" "$TMP/config/kdeglobals" ;;   # never the real kdeglobals
esac
# the translation of the build (the installed one would win otherwise)
MO="$(dirname "$APP")/rebreeze-store.mo"
if [ -f "$MO" ]; then
    mkdir -p "$TMP/locale/de/LC_MESSAGES" && cp "$MO" "$TMP/locale/de/LC_MESSAGES/"
    export REBREEZE_LOCALE_DIR="$TMP/locale"
fi

# a system bus of its own with nothing on it but the made-up PackageKit.
# SAFETY: no service folders, so it can start nothing (see the settings
# app's tests/run.sh)
printf '<busconfig><type>session</type><listen>unix:path=%s</listen><policy context="default"><allow send_destination="*" eavesdrop="true"/><allow eavesdrop="true"/><allow own="*"/></policy></busconfig>\n' \
    "$TMP/runtime/system_bus" >"$TMP/sysbus.conf"
XDG_RUNTIME_DIR="$TMP/runtime" dbus-daemon --config-file="$TMP/sysbus.conf" --fork --print-pid >"$TMP/sysbus.pid" 2>/dev/null
export DBUS_SYSTEM_BUS_ADDRESS="unix:path=$TMP/runtime/system_bus"
python3 "$HERE/fake-packagekit.py" "$TMP/packagekit.log" --metered "${REBREEZE_TEST_METERED:-4}" 2>>"$TMP/packagekit.log" &
FAKEPK=$!
for i in 1 2 3 4 5 6 7 8 9 10; do grep -q READY "$TMP/packagekit.log" 2>/dev/null && break; sleep 0.5; done

# set before the private bus starts: services it starts on demand must find
# the nested KWin. With the real session's WAYLAND_DISPLAY and a private
# runtime folder they abort, and every crash is reported to the real session
export WAYLAND_DISPLAY=rbtest-store QT_QPA_PLATFORM=wayland
ulimit -c 0
dbus-run-session -- bash -c '
    kwin_wayland --virtual --width 1280 --height 800 --socket rbtest-store --no-lockscreen >"$1/kwin.log" 2>&1 &
    K=$!
    sleep 3
    LANGUAGE=${REBREEZE_TEST_LANGUAGE:-en} QT_FORCE_STDERR_LOGGING=1 WAYLAND_DISPLAY=rbtest-store QT_QPA_PLATFORM=wayland \
        REBREEZE_STORE_JOB_TIMEOUT_MS=1500 REBREEZE_STORE_TEST="$2" REBREEZE_STORE_SHOTS="$4" timeout ${REBREEZE_TEST_TIMEOUT:-120} "$3" >"$1/app.log" 2>&1
    echo $? >"$1/status"
    # the services first, then KWin: else they abort, and every crash is
    # reported to the real session
    for p in $(pgrep -u "$(id -u)"); do
        [ "$p" = $$ ] || [ "$p" = "$K" ] && continue
        tr "\0" "\n" <"/proc/$p/environ" 2>/dev/null | grep -qxF "DBUS_SESSION_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS" && kill "$p" 2>/dev/null
    done
    sleep 1
    kill $K; sleep 1; kill -9 $K 2>/dev/null
' _ "$TMP" "$QML" "$APP" "$SHOTS" </dev/null >/dev/null 2>&1

[ -n "${REBREEZE_TEST_PKLOG:-}" ] && cp "$TMP/packagekit.log" "$REBREEZE_TEST_PKLOG"
grep -E "PASS|FAIL|RESULT|SHOT" "$TMP/app.log" | sed -E 's/^.*(PASS|FAIL|RESULT|SHOT)/\1/'
grep -E "qrc:|TypeError|ReferenceError|file:" "$TMP/app.log" | grep -v /usr/ | sort -u | head -20
# the real document portal must still be mounted (see CLAUDE.md)
if [ -d "/run/user/$(id -u)/doc" ] && ! findmnt -t fuse.portal "/run/user/$(id -u)/doc" >/dev/null 2>&1; then
    echo "WARNING: /run/user/$(id -u)/doc is no longer a fuse.portal mount – systemctl --user restart xdg-document-portal.service" >&2
fi
exit "$(cat "$TMP/status")"
