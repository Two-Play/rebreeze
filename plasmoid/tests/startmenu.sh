#!/bin/bash
# Loads the start menu with plasmawindowed in a throw-away session (nested
# KWin, private D-Bus, home, configuration, data and runtime folder) and
# runs tests/startmenu-test.qml in a private copy of it. Nothing is
# installed.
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
# the driver goes before the last closing brace
{ sed '$d' "$MENU"; sed "s|TEST_SHOTS|\"$SHOTS\"|g" "$HERE/startmenu-test.qml"; echo '}'; } >"$TMP/menu.qml"
cp "$TMP/menu.qml" "$MENU"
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
timeout 90 dbus-run-session -- bash -c '
    kwin_wayland --virtual --width 1280 --height 900 --socket rbtest-start --no-lockscreen >"$1/kwin.log" 2>&1 &
    K=$!
    for _ in $(seq 100); do [ -S "$XDG_RUNTIME_DIR/rbtest-start" ] && break; sleep 0.2; done
    kbuildsycoca6 >/dev/null 2>&1
    WAYLAND_DISPLAY=rbtest-start QT_QPA_PLATFORM=wayland plasmawindowed org.kde.rebreeze.startmenu >"$1/app.log" 2>&1 &
    A=$!
    for _ in $(seq 100); do grep -q "RESULT\|error when loading" "$1/app.log" && break; sleep 0.5; done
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
grep -q "RESULT .* 0 failed" "$TMP/app.log"
