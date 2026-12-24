#!/bin/bash
# Loads the quick settings plasmoid or the task bar with plasmawindowed in a
# throw-away session (nested KWin, private D-Bus, home, configuration, data and
# runtime folder) and runs tests/<name>-test.qml in a private copy of it.
# Nothing is installed, and nothing the plasmoid does reaches the real session:
# the drivers create tiles/rows on their own and give the airplane logic
# stand-in objects; the task bar test opens a few calculator windows (kcalc) of its own.
#
#   plasmoid/tests/panel.sh quicksettings|tasks [folder for screenshots]
set -u
NAME=${1:?quicksettings or tasks}
SHOTS=${2:-}
HERE=$(cd "$(dirname "$0")" && pwd)
case "$NAME" in
quicksettings) ID=org.kde.rebreeze.quicksettings; TARGET=QuickPanel.qml ;;
tasks) ID=org.kde.rebreeze.tasks; TARGET=main.qml ;;
*) echo "unknown: $NAME"; exit 2 ;;
esac
TMP=$(mktemp -d)
# SAFETY: see apps/files/tests/run.sh
cleanup() {
    fusermount3 -u -z "$TMP/runtime/doc" 2>/dev/null
    rm -rf --one-file-system "$TMP"
}
trap cleanup EXIT
mkdir -p "$TMP/config" "$TMP/cache" "$TMP/state" "$TMP/runtime" "$TMP/data/plasma/plasmoids" "$TMP/home"
chmod 700 "$TMP/runtime"
: >"$TMP/runtime/doc"
[ -n "$SHOTS" ] && mkdir -p "$SHOTS" && SHOTS=$(cd "$SHOTS" && pwd)

cp -r "$HERE/../$ID" "$TMP/data/plasma/plasmoids/"
UI="$TMP/data/plasma/plasmoids/$ID/contents/ui"
mkdir -p "$TMP/data/plasma/desktoptheme"
cp -r "$HERE/../../desktoptheme/rebreeze" "$TMP/data/plasma/desktoptheme/"
printf '[Theme]\nname=rebreeze\n' >"$TMP/config/plasmarc"
# the driver goes before the last closing brace; QtTest for key and wheel events
# (the task bar: inside the full representation, two braces from the end)
if [ "$NAME" = tasks ]; then
    { head -n -2 "$UI/$TARGET"; cat "$HERE/$NAME-test.qml"; printf '    }\n}\n'; } >"$TMP/driven.qml"
    # one cell per window, not one per app (all clocks are the same app)
    sed -i 's/groupMode: TaskManager.TasksModel.GroupApplications/groupMode: TaskManager.TasksModel.GroupDisabled/' "$TMP/driven.qml"
else
    { sed '$d' "$UI/$TARGET"; cat "$HERE/$NAME-test.qml"; echo '}'; } >"$TMP/driven.qml"
fi
sed -i '0,/^import QtQuick$/s//import QtQuick\nimport QtTest/' "$TMP/driven.qml"
cp "$TMP/driven.qml" "$UI/$TARGET"
if [ "$NAME" = quicksettings ]; then
    sed -i "s/preferredRepresentation: compactRepresentation/preferredRepresentation: fullRepresentation/" "$UI/main.qml"
fi

export XDG_RUNTIME_DIR="$TMP/runtime" HOME="$TMP/home" XDG_CONFIG_HOME="$TMP/config" XDG_CACHE_HOME="$TMP/cache" \
       XDG_STATE_HOME="$TMP/state" XDG_DATA_HOME="$TMP/data" XDG_CURRENT_DESKTOP=KDE QT_FORCE_STDERR_LOGGING=1 \
       LANGUAGE=${REBREEZE_TEST_LANGUAGE:-en}
unset DBUS_SESSION_BUS_ADDRESS DISPLAY
# set before the private bus starts (see startmenu.sh)
export WAYLAND_DISPLAY=rbtest-panel QT_QPA_PLATFORM=wayland
ulimit -c 0
timeout 120 dbus-run-session -- bash -c '
    kwin_wayland --virtual --width 1280 --height 900 --socket rbtest-panel --no-lockscreen >"$1/kwin.log" 2>&1 &
    K=$!
    for _ in $(seq 100); do [ -S "$XDG_RUNTIME_DIR/rbtest-panel" ] && break; sleep 0.2; done
    kbuildsycoca6 >/dev/null 2>&1
    export WAYLAND_DISPLAY=rbtest-panel QT_QPA_PLATFORM=wayland
    plasmawindowed "$3" >"$1/app.log" 2>&1 &
    A=$!
    # windows of their own for the task bar test: eight calculators, one task each
    # (plasmawindowed is one process per session, so it cannot supply them)
    CALCS=()
    if [ "$2" = tasks ]; then
        sleep 3
        for i in 1 2 3 4 5 6 7 8; do
            kcalc >/dev/null 2>&1 &
            CALCS+=($!)
        done
    fi
    for _ in $(seq 120); do grep -q "RESULT\|error when loading" "$1/app.log" && break; sleep 0.5; done
    sleep 1
    kill $A "${CALCS[@]}" 2>/dev/null
    for p in $(pgrep -u "$(id -u)"); do
        [ "$p" = $$ ] || [ "$p" = "$K" ] && continue
        tr "\0" "\n" <"/proc/$p/environ" 2>/dev/null | grep -qxF "DBUS_SESSION_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS" && kill "$p" 2>/dev/null
    done
    sleep 1
    kill $K
' _ "$TMP" "$NAME" "$ID" </dev/null >/dev/null 2>&1

grep -E "PASS|FAIL|RESULT" "$TMP/app.log" | sed -E 's/^.*(PASS|FAIL|RESULT)/\1/'
grep -E "error when loading|TypeError|ReferenceError|Unable to assign|is not a type|not installed|$ID/contents" "$TMP/app.log" | sed "s|$TMP|<tmp>|g" | sort -u | head -20
for p in $(pgrep -u "$(id -u)"); do
    (tr '\0' '\n' <"/proc/$p/environ") 2>/dev/null | grep -qxF "XDG_RUNTIME_DIR=$TMP/runtime" && [ "$p" != $$ ] && kill "$p" 2>/dev/null
done
[ -n "${REBREEZE_TEST_LOG:-}" ] && cp "$TMP/app.log" "$REBREEZE_TEST_LOG"
REAL_DOC="/run/user/$(id -u)/doc"
if [ -d "$REAL_DOC" ] && ! findmnt -t fuse.portal "$REAL_DOC" >/dev/null 2>&1; then
    echo "FAIL the real document portal ($REAL_DOC) is no longer mounted: systemctl --user restart xdg-document-portal.service"
    exit 1
fi
grep -q "RESULT .* 0 failed" "$TMP/app.log"
