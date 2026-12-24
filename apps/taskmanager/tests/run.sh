#!/bin/bash
# Runs tests/pages.qml in a throw-away session: a nested KWin without its
# own window, a private D-Bus session bus, a private configuration and a
# private runtime folder, so the real shortcuts and settings are not
# touched. The runtime folder matters: a service started on the test bus
# (e.g. xdg-document-portal) would otherwise take over /run/user/<uid>/doc
# of the real session and break its Flatpak apps.
#
# The hardware tabs read a fake /sys and /proc (tests/fakeroot.sh, through
# REBREEZE_TASKMANAGER_ROOT) whose readings change every second: never the
# real battery, sensors, fans, drives or graphics cards. The process list
# reads the real /proc.
#
# Signals: the test pauses, resumes and offers to kill only processes it
# starts itself (a "sleep" and a copy of sleep called "plasmashell", for
# the warning about the desktop's processes); their pids go to the app in
# REBREEZE_TASKMANAGER_TEST_PIDS (third and fourth: two copies of sleep that
# ignore SIGTERM, for the "still running?" questions after "End task"; the
# clean-up ends them with SIGKILL). Other users' processes go to a fake
# helper instead of pkexec, which only writes down its arguments: no
# password prompt, nothing is sent or changed. The priority steps change
# nice, scheduling and I/O class of the test's own "sleep" only.
# signalstest and prioritytest (next to the app, if built) run in the
# same throw-away session first.
#
#   apps/taskmanager/tests/run.sh [rebreeze-taskmanager of the test build] [folder for screenshots]
#
#   REBREEZE_TEST_SCHEME=light|dark   colour scheme (default: a copy of the user's)
#   REBREEZE_TEST_LANGUAGE=de         German (the translation of the build)
set -u
APP=${1:-${XDG_CACHE_HOME:-$HOME/.cache}/rebreeze/taskmanager-test-build/rebreeze-taskmanager}
# only a test build (cmake -DREBREEZE_TEST_HOOKS=ON, tools/build.sh) obeys
# the test switches; a normal or installed program ignores them
if ! "$APP" --has-test-hooks >/dev/null 2>&1; then
    echo "$APP is no test build (or missing): its test switches are compiled out. Use the test build, ~/.cache/rebreeze/taskmanager-test-build (tools/build.sh: rebreeze_test_build)." >&2
    exit 2
fi
SHOTS=${2:-}
HERE=$(cd "$(dirname "$0")" && pwd)
QML="$HERE/pages.qml"
REPO=$(cd "$HERE/../../.." && pwd)
# short: KIO and other services fail with long runtime folder paths
TMP=$(mktemp -d /tmp/rbtm.XXXXXX)
ANIMATE=
# SAFETY: a private D-Bus session can start its own xdg-document-portal,
# which mounts a live view of the user's real files at
# $XDG_RUNTIME_DIR/doc; deleting through that view deletes the real files.
# A plain file "doc" keeps the portal from mounting there, and the clean-up
# never crosses into another file system (rm --one-file-system), after
# unmounting anything that got mounted anyway.
cleanup() {
    [ -n "$ANIMATE" ] && kill "$ANIMATE" 2>/dev/null
    # the two that ignore SIGTERM (pids this script started, nothing else)
    for p in ${STUBBORN1:-} ${STUBBORN2:-}; do
        (tr '\0' '\n' <"/proc/$p/environ") 2>/dev/null | grep -qxF "XDG_RUNTIME_DIR=$TMP/runtime" && kill -9 "$p" 2>/dev/null
    done
    # services the private bus started (secret store, portals, …) stay
    # behind: end those with this test's runtime folder, nothing else
    # (a paused test process first goes on, else it would not end)
    for p in $(pgrep -u "$(id -u)"); do
        [ "$p" != $$ ] && (tr '\0' '\n' <"/proc/$p/environ") 2>/dev/null | grep -qxF "XDG_RUNTIME_DIR=$TMP/runtime" \
            && kill -CONT "$p" 2>/dev/null && kill "$p" 2>/dev/null
    done
    fusermount3 -u -z "$TMP/runtime/doc" 2>/dev/null
    rm -rf --one-file-system "$TMP"
}
trap cleanup EXIT
mkdir -p "$TMP/config" "$TMP/cache" "$TMP/state" "$TMP/data" "$TMP/runtime"
chmod 700 "$TMP/runtime"
: >"$TMP/runtime/doc"   # see SAFETY above
case "${REBREEZE_TEST_SCHEME:-}" in
    light) cp "$REPO/colors/ReBreezePetrolLight.colors" "$TMP/config/kdeglobals" ;;
    dark)  cp "$REPO/colors/ReBreezePetrol.colors" "$TMP/config/kdeglobals" ;;
    *)     [ -f "$HOME/.config/kdeglobals" ] && cp "$HOME/.config/kdeglobals" "$TMP/config/" ;;
esac
# the translation of the build (REBREEZE_TEST_LANGUAGE=de), in the private data folder
MO="$(dirname "$APP")/rebreeze-taskmanager.mo"
[ -f "$MO" ] && mkdir -p "$TMP/data/locale/de/LC_MESSAGES" && cp "$MO" "$TMP/data/locale/de/LC_MESSAGES/"

# the fake hardware, as many logical processors as the real /proc/stat has
# (the core bars come from there)
bash "$HERE/fakeroot.sh" "$TMP/root" "$(nproc --all)" || exit 1
bash "$HERE/fakeroot.sh" animate "$TMP/root" &
ANIMATE=$!

export XDG_RUNTIME_DIR="$TMP/runtime"
unset DBUS_SESSION_BUS_ADDRESS

# the processes the signal tests may pause and resume: started here, with
# the private runtime folder in their environment (the clean-up ends them)
mkdir -p "$TMP/bin"
cp "$(command -v sleep)" "$TMP/bin/plasmashell"
# (with a bare environment: the details dialog shows it, and screenshots
# must not show the real one)
TESTENV=(env -i -C "$TMP" "XDG_RUNTIME_DIR=$TMP/runtime" PATH=/usr/bin:/bin LANG=C.UTF-8 REBREEZE_TEST_PROCESS=1)
"${TESTENV[@]}" sleep 900 </dev/null >/dev/null 2>&1 &
SLEEPER=$!
"${TESTENV[@]}" "$TMP/bin/plasmashell" 900 </dev/null >/dev/null 2>&1 &
FAKESHELL=$!
# two that ignore SIGTERM (the shell ignores it, exec keeps that)
"${TESTENV[@]}" sh -c 'trap "" TERM; exec sleep 900' </dev/null >/dev/null 2>&1 &
STUBBORN1=$!
disown $STUBBORN1
"${TESTENV[@]}" sh -c 'trap "" TERM; exec sleep 900' </dev/null >/dev/null 2>&1 &
STUBBORN2=$!
disown $STUBBORN2
# instead of pkexec: writes down what it would run, sends nothing
printf '#!/bin/sh\necho "$@" >>"%s"\nexit 126\n' "$TMP/elevate.log" >"$TMP/bin/elevate"
chmod 700 "$TMP/bin/elevate"

# set before the private bus starts: services it starts on demand must find
# the nested KWin. With the real session's WAYLAND_DISPLAY and a private
# runtime folder they abort, and every crash is reported to the real session
export WAYLAND_DISPLAY=rbtest-tm QT_QPA_PLATFORM=wayland
ulimit -c 0
dbus-run-session -- bash -c '
    export XDG_CONFIG_HOME="$1/config" XDG_CACHE_HOME="$1/cache" XDG_STATE_HOME="$1/state" XDG_DATA_HOME="$1/data"
    export REBREEZE_TASKMANAGER_ROOT="$1/root"
    export REBREEZE_TASKMANAGER_ELEVATE="$1/bin/elevate" REBREEZE_TASKMANAGER_ELEVATE_LOG="$1/elevate.log"
    export REBREEZE_TASKMANAGER_TEST_PIDS="$5"
    # the signal and priority unit tests, in the same throw-away session
    for t in signalstest prioritytest; do
        T="$(dirname "$3")/$t"
        [ -x "$T" ] || continue
        (cd "$1" && QT_QPA_PLATFORM=offscreen REBREEZE_TASKMANAGER_ELEVATE= timeout 60 "$T" >"$1/$t.log" 2>&1)
        echo $? >"$1/$t.status"
    done
    export XDG_CURRENT_DESKTOP=KDE
    kwin_wayland --virtual --width 1280 --height 800 --socket rbtest-tm --no-lockscreen >"$1/kwin.log" 2>&1 &
    K=$!
    sleep 3
    LANGUAGE=${REBREEZE_TEST_LANGUAGE:-en} QT_FORCE_STDERR_LOGGING=1 WAYLAND_DISPLAY=rbtest-tm QT_QPA_PLATFORM=wayland \
        REBREEZE_TASKMANAGER_TEST="$2" REBREEZE_TASKMANAGER_SHOTS="$4" timeout ${REBREEZE_TEST_TIMEOUT:-480} "$3" >"$1/app.log" 2>&1
    echo $? >"$1/status"
    # the services first, then KWin: else they abort, and every crash is
    # reported to the real session
    for p in $(pgrep -u "$(id -u)"); do
        [ "$p" = $$ ] || [ "$p" = "$K" ] && continue
        tr "\0" "\n" <"/proc/$p/environ" 2>/dev/null | grep -qxF "DBUS_SESSION_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS" && kill "$p" 2>/dev/null
    done
    sleep 1
    kill $K; sleep 1; kill -9 $K 2>/dev/null
' _ "$TMP" "$QML" "$APP" "$SHOTS" "$SLEEPER,$FAKESHELL,$STUBBORN1,$STUBBORN2" </dev/null >/dev/null 2>&1

for t in signalstest prioritytest; do
    [ -f "$TMP/$t.status" ] || continue
    grep -E "^(FAIL|Totals)" "$TMP/$t.log" | sed "s/^/$t: /"
    grep -A3 "^FAIL" "$TMP/$t.log" | head -20
done

grep -E "PASS|FAIL|RESULT|SHOT" "$TMP/app.log" | sed -E 's/^.*(PASS|FAIL|RESULT|SHOT)/\1/'
grep -E "qrc:|TypeError|ReferenceError|file:" "$TMP/app.log" | grep -v /usr/ | sort -u | head -20
STATUS=$(cat "$TMP/status")
for t in signalstest prioritytest; do
    [ -f "$TMP/$t.status" ] && [ "$(cat "$TMP/$t.status")" != 0 ] && STATUS=1
done
# the real document portal must still be mounted (a private bus must not have taken it over)
if [ -d "/run/user/$(id -u)/doc" ] && ! findmnt -t fuse.portal "/run/user/$(id -u)/doc" >/dev/null 2>&1; then
    echo "WARNING: /run/user/$(id -u)/doc is no longer a fuse.portal mount: systemctl --user restart xdg-document-portal.service" >&2
    STATUS=1
fi
exit "$STATUS"
