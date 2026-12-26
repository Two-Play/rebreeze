#!/bin/bash
# Loads the start menu with plasmawindowed in a throw-away session (nested
# KWin, private D-Bus, home, configuration, data and runtime folder) and
# runs tests/startmenu-test.qml in a private copy of it. Nothing is
# installed.
#
# The search is tried with the real KRunner plugins of the system, on test
# data only: test apps in the private data folder (their Exec is "true"),
# test documents in the private home folder and a file index (Baloo) of its
# own, kept in the private data folder. What starts something outside the
# menu (a command line, a folder in the file manager) is only recorded.
#
#   plasmoid/tests/startmenu.sh [folder for screenshots]
set -u
SHOTS=${1:-}
HERE=$(cd "$(dirname "$0")" && pwd)
ID=org.kde.rebreeze.startmenu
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
# with the Plasma theme of ReBreeze (hover and menus as users see them)
mkdir -p "$TMP/data/plasma/desktoptheme"
cp -r "$HERE/../../desktoptheme/rebreeze" "$TMP/data/plasma/desktoptheme/"
printf '[Theme]\nname=rebreeze\n' >"$TMP/config/plasmarc"
MENU="$TMP/data/plasma/plasmoids/$ID/contents/ui/StartMenu.qml"
# the driver goes before the last closing brace; QtTest for key events
{ sed '$d' "$MENU"; sed "s|TEST_SHOTS|\"$SHOTS\"|g" "$HERE/startmenu-test.qml"; echo '}'; } >"$TMP/menu.qml"
sed -i '0,/^import QtQuick$/s//import QtQuick\nimport QtTest/' "$TMP/menu.qml"
cp "$TMP/menu.qml" "$MENU"
# command lines and folders the menu would open are recorded, not started
MAIN="$(dirname "$MENU")/main.qml"
sed -i 's|^PlasmoidItem {$|PlasmoidItem {\n    property var testRan: []\n    property var testOpened: []|
        s|^\( *\)launcher\.connectSource(command);$|\1testRan = testRan.concat([command]);|
        s|^\( *\)Qt\.openUrlExternally(url);$|\1testOpened = testOpened.concat([String(url)]);|' "$MAIN"
grep -q 'testRan = testRan.concat' "$MAIN" && grep -q 'testOpened = testOpened.concat' "$MAIN" \
    || { echo "FAIL the test could not replace the launchers in main.qml"; exit 1; }
# the German texts (REBREEZE_TEST_LANGUAGE=de)
PO="$HERE/../../translations/de/LC_MESSAGES/plasma_applet_$ID.po"
if command -v msgfmt >/dev/null 2>&1; then
    mkdir -p "$TMP/data/locale/de/LC_MESSAGES"
    msgfmt -o "$TMP/data/locale/de/LC_MESSAGES/plasma_applet_$ID.mo" "$PO" 2>/dev/null
fi

# ── test data for the search ──────────────────────────────────────────────
# apps: one with a ReBreeze id, one without, and a stand-in for the ReBreeze
# settings app (the menu then offers its pages); none of them starts anything
# (each with a command line of its own: KRunner lists a command only once)
mkdir -p "$TMP/data/applications" "$TMP/home/Documents"
app() { printf '[Desktop Entry]\nType=Application\nName=%s\nExec=true %s\nIcon=%s\nCategories=Utility;\n' "$2" "$1" "$3" >"$TMP/data/applications/$1.desktop"; }
app org.kde.rebreeze.quillfeather "Quillfeather Notes" accessories-text-editor
app quillfeather-viewer "Quillfeather Viewer" document-viewer
app org.kde.rebreeze.settings "ReBreeze Settings" preferences-system
# documents, one with a name that would be markup or shell syntax
echo "quillfeather report"  >"$TMP/home/Documents/quillfeather-report.txt"
echo "quillfeather budget"  >"$TMP/home/Documents/quillfeather budget.txt"
echo "quillfeather markup"  >"$TMP/home/Documents/quillfeather <b>bold<b> & 'q' \$(x).txt"
# in a window of its own show the menu, not the panel button
sed -i "s/preferredRepresentation: compactRepresentation/preferredRepresentation: fullRepresentation/" "$(dirname "$MENU")/main.qml"

# screenshots must not show the real name or picture
sed -i 's/kuser\.fullName || kuser\.loginName/"Test User"/g; s/source: kuser\.faceIconUrl/source: ""/' "$(dirname "$MENU")/Footer.qml"

export XDG_RUNTIME_DIR="$TMP/runtime" HOME="$TMP/home" XDG_CONFIG_HOME="$TMP/config" XDG_CACHE_HOME="$TMP/cache" \
       XDG_STATE_HOME="$TMP/state" XDG_DATA_HOME="$TMP/data" XDG_CURRENT_DESKTOP=KDE QT_FORCE_STDERR_LOGGING=1 \
       LANGUAGE=${REBREEZE_TEST_LANGUAGE:-en}
unset DBUS_SESSION_BUS_ADDRESS DISPLAY
# set before the private bus starts: services it starts on demand must find
# the nested KWin. With the real session's WAYLAND_DISPLAY and a private
# runtime folder they abort, and every crash is reported to the real session
export WAYLAND_DISPLAY=rbtest-start QT_QPA_PLATFORM=wayland
ulimit -c 0
timeout 240 dbus-run-session -- bash -c '
    kwin_wayland --virtual --width 1280 --height 900 --socket rbtest-start --no-lockscreen >"$1/kwin.log" 2>&1 &
    K=$!
    for _ in $(seq 100); do [ -S "$XDG_RUNTIME_DIR/rbtest-start" ] && break; sleep 0.2; done
    kbuildsycoca6 >/dev/null 2>&1
    # a file index of the test documents only: HOME and the data folder are private
    BALOO=/usr/libexec/kf6/baloo_file
    [ -x "$BALOO" ] || BALOO=$(command -v baloo_file6 baloo_file 2>/dev/null | head -n 1)
    if [ -n "$BALOO" ] && command -v baloosearch6 >/dev/null 2>&1; then
        "$BALOO" >"$1/baloo.log" 2>&1 &
        for _ in $(seq 60); do [ "$(baloosearch6 quillfeather 2>/dev/null | grep -c Documents/)" -ge 3 ] && break; sleep 0.25; done
    fi
    WAYLAND_DISPLAY=rbtest-start QT_QPA_PLATFORM=wayland plasmawindowed org.kde.rebreeze.startmenu >"$1/app.log" 2>&1 &
    A=$!
    for _ in $(seq 400); do grep -q "RESULT\|error when loading" "$1/app.log" && break; sleep 0.5; done
    sleep 1
    kill $A
    # the services first, then KWin: else they abort, and every crash is
    # reported to the real session
    for p in $(pgrep -u "$(id -u)"); do
        [ "$p" = $$ ] || [ "$p" = "$K" ] && continue
        tr "\0" "\n" <"/proc/$p/environ" 2>/dev/null | grep -qxF "DBUS_SESSION_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS" && kill "$p" 2>/dev/null
    done
    sleep 1
    kill $K
' _ "$TMP" </dev/null >/dev/null 2>&1

# the generated list of settings pages follows the settings app
"$HERE/../../tools/sync-settings-pages.py" --check || echo "FAIL the list of settings pages is out of date" >>"$TMP/app.log"
grep -E "PASS|FAIL|RESULT" "$TMP/app.log" | sed -E 's/^.*(PASS|FAIL|RESULT)/\1/'
grep -E "error when loading|TypeError|ReferenceError|startmenu/contents" "$TMP/app.log" | sed "s|$TMP|<tmp>|g" | sort -u | head -20
# services the private bus started stay behind: end those with this runtime folder only
for p in $(pgrep -u "$(id -u)"); do
    (tr '\0' '\n' <"/proc/$p/environ") 2>/dev/null | grep -qxF "XDG_RUNTIME_DIR=$TMP/runtime" && [ "$p" != $$ ] && kill "$p" 2>/dev/null
done
[ -n "${REBREEZE_TEST_LOG:-}" ] && cp "$TMP/app.log" "$REBREEZE_TEST_LOG"
# the real document portal must still be mounted (see CLAUDE.md)
REAL_DOC="/run/user/$(id -u)/doc"
if [ -d "$REAL_DOC" ] && ! findmnt -t fuse.portal "$REAL_DOC" >/dev/null 2>&1; then
    echo "FAIL the real document portal ($REAL_DOC) is no longer mounted: systemctl --user restart xdg-document-portal.service"
    exit 1
fi
grep -q "RESULT .* 0 failed" "$TMP/app.log" && ! grep -q "FAIL" "$TMP/app.log"
