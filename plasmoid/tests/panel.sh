#!/bin/bash
# Loads a plasmoid with plasmawindowed in a throw-away session (nested KWin,
# private D-Bus, home, configuration, data and runtime folder) and runs
# tests/<name>-test.qml in a private copy of it.
# Nothing is installed, and nothing the plasmoid does reaches the real session:
# the drivers create tiles/rows on their own and give the airplane logic
# stand-in objects; the task bar test opens a few calculator windows (kcalc) of
# its own; blocking sleep talks to stand-ins for PowerDevil's services on the
# private bus (tests/fake-policyagent.py), never to the real ones.
#
#   plasmoid/tests/panel.sh quicksettings|look|tasks|startbutton|datetime [folder for screenshots]
#
#   quicksettings  logic and keyboard of the quick settings, with their real backends
#   look           the quick settings with stand-in backends (tests/fakes): hover,
#                  pressed and focus states, every page; takes the pictures
#   tasks          the task bar
#   startbutton    the start menu's button in the panel
#   datetime       the date and time applet
#
#   REBREEZE_TEST_COLORS=colors/ReBreezePetrolLight.colors plasmoid/tests/panel.sh look shots
set -u
NAME=${1:?quicksettings, look, tasks, startbutton or datetime}
SHOTS=${2:-}
HERE=$(cd "$(dirname "$0")" && pwd)
case "$NAME" in
quicksettings|look) ID=org.kde.rebreeze.quicksettings; TARGET=QuickPanel.qml ;;
tasks) ID=org.kde.rebreeze.tasks; TARGET=main.qml ;;
startbutton) ID=org.kde.rebreeze.startmenu; TARGET=StartMenu.qml ;;
datetime) ID=org.kde.rebreeze.datetime; TARGET=CalendarPanel.qml ;;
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
# the ReBreeze colours (dark, ice blue), or REBREEZE_TEST_COLORS=colors/<scheme>.colors
cp "${REBREEZE_TEST_COLORS:-$HERE/../../colors/ReBreezeEisblau.colors}" "$TMP/config/kdeglobals"
# the driver goes before the last closing brace; QtTest for key and wheel events
# (the task bar: inside the full representation, two braces from the end)
sed "s|TEST_SHOTS|\"$SHOTS\"|g" "$HERE/$NAME-test.qml" >"$TMP/driver.qml"
if [ "$NAME" = tasks ]; then
    { head -n -2 "$UI/$TARGET"; cat "$TMP/driver.qml"; printf '    }\n}\n'; } >"$TMP/driven.qml"
    # one cell per window, not one per app (all clocks are the same app)
    sed -i 's/groupMode: TaskManager.TasksModel.GroupApplications/groupMode: TaskManager.TasksModel.GroupDisabled/' "$TMP/driven.qml"
else
    { sed '$d' "$UI/$TARGET"; cat "$TMP/driver.qml"; echo '}'; } >"$TMP/driven.qml"
fi
sed -i '0,/^import QtQuick$/s//import QtQuick\nimport QtTest/' "$TMP/driven.qml"
cp "$TMP/driven.qml" "$UI/$TARGET"
case "$NAME" in
quicksettings|look|datetime|startbutton)
    sed -i "s/preferredRepresentation: compactRepresentation/preferredRepresentation: fullRepresentation/" "$UI/main.qml" ;;
esac
# the German texts (REBREEZE_TEST_LANGUAGE=de)
PO="$HERE/../../translations/de/LC_MESSAGES/plasma_applet_$ID.po"
if [ -f "$PO" ] && command -v msgfmt >/dev/null 2>&1; then
    mkdir -p "$TMP/data/locale/de/LC_MESSAGES"
    msgfmt -o "$TMP/data/locale/de/LC_MESSAGES/plasma_applet_$ID.mo" "$PO" 2>/dev/null
fi
# stand-in backends: pictures with test data, and nothing real to switch
[ "$NAME" = look ] && cp "$HERE"/fakes/*.qml "$UI/"
# fixed events for the calendar (the real plugins are only asked whether they load)
[ "$NAME" = datetime ] && cp "$HERE"/fakes/datetime/*.qml "$UI/"

export XDG_RUNTIME_DIR="$TMP/runtime" HOME="$TMP/home" XDG_CONFIG_HOME="$TMP/config" XDG_CACHE_HOME="$TMP/cache" \
       XDG_STATE_HOME="$TMP/state" XDG_DATA_HOME="$TMP/data" XDG_CURRENT_DESKTOP=KDE QT_FORCE_STDERR_LOGGING=1 \
       LANGUAGE=${REBREEZE_TEST_LANGUAGE:-en} TZ=${REBREEZE_TEST_TZ:-UTC}
# dates and numbers in English too, unless a language was asked for
[ -z "${REBREEZE_TEST_LANGUAGE:-}" ] && export LC_ALL=en_US.UTF-8 LANG=en_US.UTF-8
unset DBUS_SESSION_BUS_ADDRESS DISPLAY
# set before the private bus starts (see startmenu.sh)
export WAYLAND_DISPLAY=rbtest-panel QT_QPA_PLATFORM=wayland
ulimit -c 0
timeout 150 dbus-run-session -- bash -c '
    kwin_wayland --virtual --width 1280 --height 900 --socket rbtest-panel --no-lockscreen >"$1/kwin.log" 2>&1 &
    K=$!
    for _ in $(seq 100); do [ -S "$XDG_RUNTIME_DIR/rbtest-panel" ] && break; sleep 0.2; done
    kbuildsycoca6 >/dev/null 2>&1
    export WAYLAND_DISPLAY=rbtest-panel QT_QPA_PLATFORM=wayland
    # a PolicyAgent of our own on the private bus: blocking sleep ends there
    P=
    if [ "$2" = quicksettings ]; then
        python3 "$4/fake-policyagent.py" "$1/policyagent.log" >"$1/policyagent.out" 2>&1 &
        P=$!
        for _ in $(seq 50); do [ -s "$1/policyagent.log" ] && break; sleep 0.1; done
    fi
    # REBREEZE_TEST_DBUSLOG=<file>: what goes over the private bus (for debugging)
    [ -n "${REBREEZE_TEST_DBUSLOG:-}" ] && { dbus-monitor --session >"$REBREEZE_TEST_DBUSLOG" 2>&1 & sleep 0.5; }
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
    for _ in $(seq 200); do grep -q "RESULT\|error when loading" "$1/app.log" && break; sleep 0.5; done
    sleep 1
    kill $A "${CALCS[@]}" 2>/dev/null
    # the plasmoid is gone: what it held at the PolicyAgent must be gone too
    if [ -n "$P" ]; then
        sleep 1
        echo "after-exit $(tail -n 1 "$1/policyagent.log")" >"$1/policyagent.end"
        kill $P 2>/dev/null
    fi
    for p in $(pgrep -u "$(id -u)"); do
        [ "$p" = $$ ] || [ "$p" = "$K" ] && continue
        tr "\0" "\n" <"/proc/$p/environ" 2>/dev/null | grep -qxF "DBUS_SESSION_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS" && kill "$p" 2>/dev/null
    done
    sleep 1
    kill $K
' _ "$TMP" "$NAME" "$ID" "$HERE" </dev/null >/dev/null 2>&1

grep -E "PASS|FAIL|RESULT" "$TMP/app.log" | sed -E 's/^.*(PASS|FAIL|RESULT)/\1/'
grep -E "error when loading|TypeError|ReferenceError|Unable to assign|is not a type|not installed|$ID/contents" "$TMP/app.log" | sed "s|$TMP|<tmp>|g" | sort -u | head -20
EXTRA=0
# the shared highlight of the panel buttons is one file, copied into each plasmoid
for f in "$HERE"/../org.kde.rebreeze.*/contents/ui/PanelHighlight.qml; do
    if ! cmp -s "$f" "$HERE/../org.kde.rebreeze.quicksettings/contents/ui/PanelHighlight.qml"; then
        echo "FAIL PanelHighlight.qml differs: $f"
        EXTRA=1
    fi
done
if [ "$NAME" = quicksettings ]; then
    # what the stand-in saw: taken, released, taken again (the driver leaves it on)
    # (settled states only: sleep and screen locking are two calls)
    SEQ=$(grep -oE '^sleep=([0-9]+) screen=\1 ' "$TMP/policyagent.log" 2>/dev/null | uniq | tr -d '\n')
    case "$SEQ" in
    "sleep=0 screen=0 sleep=1 screen=1 sleep=0 screen=0 sleep=1 screen=1 "*) echo "PASS the stand-in saw sleep and screen locking: blocked, released, blocked" ;;
    *) echo "FAIL the stand-in saw: $SEQ"; EXTRA=1 ;;
    esac
    # written by the stand-in after the plasmoid's process ended
    if grep -q "^after-exit sleep=0 screen=0 " "$TMP/policyagent.end" 2>/dev/null; then
        echo "PASS nothing is blocked any more after the plasmoid ended"
    else
        echo "FAIL an inhibition survived the plasmoid: $(cat "$TMP/policyagent.end" 2>/dev/null)"
        EXTRA=1
    fi
fi
for p in $(pgrep -u "$(id -u)"); do
    (tr '\0' '\n' <"/proc/$p/environ") 2>/dev/null | grep -qxF "XDG_RUNTIME_DIR=$TMP/runtime" && [ "$p" != $$ ] && kill "$p" 2>/dev/null
done
[ -n "${REBREEZE_TEST_LOG:-}" ] && cp "$TMP/app.log" "$REBREEZE_TEST_LOG"
REAL_DOC="/run/user/$(id -u)/doc"
if [ -d "$REAL_DOC" ] && ! findmnt -t fuse.portal "$REAL_DOC" >/dev/null 2>&1; then
    echo "FAIL the real document portal ($REAL_DOC) is no longer mounted: systemctl --user restart xdg-document-portal.service"
    exit 1
fi
[ "$EXTRA" = 0 ] && grep -q "RESULT .* 0 failed" "$TMP/app.log"
