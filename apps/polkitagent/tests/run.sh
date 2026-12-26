#!/bin/bash
# Runs tests/pages.qml in a throw-away session, once with a light and once
# with a dark ReBreeze colour scheme: a nested KWin without its own window,
# a private D-Bus session bus, a private configuration and a private
# runtime folder. The agent runs in its test mode (REBREEZE_POLKIT_TEST):
# made-up requests, no polkitd, no polkit-agent-helper-1; on top of that
# the system bus points nowhere, so nothing can reach the real polkitd.
#
#   apps/polkitagent/tests/run.sh [rebreeze-polkit-agent of the test build] [folder for screenshots]
#
# The screenshots go to <folder>/light and <folder>/dark.
set -u
APP=${1:-${XDG_CACHE_HOME:-$HOME/.cache}/rebreeze/polkitagent-test-build/rebreeze-polkit-agent}
# only a test build (cmake -DREBREEZE_TEST_HOOKS=ON, tools/build.sh) obeys
# the test switches; a normal or installed program ignores them
if ! "$APP" --has-test-hooks >/dev/null 2>&1; then
    echo "$APP is no test build (or missing): its test switches are compiled out. Use the test build, ~/.cache/rebreeze/polkitagent-test-build (tools/build.sh: rebreeze_test_build)." >&2
    exit 2
fi
SHOTS=${2:-}
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../../.." && pwd)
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
}
trap cleanup EXIT
mkdir -p "$TMP/config" "$TMP/cache" "$TMP/state" "$TMP/data" "$TMP/runtime" "$TMP/share/icons"
chmod 700 "$TMP/runtime"
: >"$TMP/runtime/doc"   # see SAFETY above
# solid windows: the screenshots show the colours themselves, not
# whatever happens to be behind the see-through window
printf '[Glass]\nTransparency=false\n' >"$TMP/config/rebreezerc"
# the ReBreeze icon theme when it is installed (read only, through links
# in a folder of its own; the private data folder stays empty)
ICONS=breeze
if [ -f "$HOME/.local/share/icons/ReBreezeFluent/index.theme" ]; then
    ln -s "$HOME/.local/share/icons/ReBreezeFluent" "$TMP/share/icons/ReBreezeFluent"
    ICONS=ReBreezeFluent
fi
# the German translation from the build folder (REBREEZE_TEST_LANGUAGE=de)
if [ -f "$(dirname "$APP")/rebreeze-polkit-agent.mo" ]; then
    mkdir -p "$TMP/share/locale/de/LC_MESSAGES"
    cp "$(dirname "$APP")/rebreeze-polkit-agent.mo" "$TMP/share/locale/de/LC_MESSAGES/"
fi

export XDG_RUNTIME_DIR="$TMP/runtime"
# all private folders before the private bus starts: what the bus starts
# inherits them (and finds nothing of the real session)
export XDG_CONFIG_HOME="$TMP/config" XDG_CACHE_HOME="$TMP/cache" XDG_STATE_HOME="$TMP/state" XDG_DATA_HOME="$TMP/data"
export XDG_DATA_DIRS="$TMP/share:${XDG_DATA_DIRS:-/usr/local/share:/usr/share}"
export XDG_CURRENT_DESKTOP=KDE
unset DBUS_SESSION_BUS_ADDRESS
# never the real system bus (polkitd lives there)
export DBUS_SYSTEM_BUS_ADDRESS="unix:path=$TMP/no-system-bus"

# set before the private bus starts: services it starts on demand must find
# the nested KWin. With the real session's WAYLAND_DISPLAY and a private
# runtime folder they abort, and every crash is reported to the real session
export WAYLAND_DISPLAY=rbtest-pk QT_QPA_PLATFORM=wayland
ulimit -c 0

status=0
for variant in light:ReBreezeEisblauLight dark:ReBreezeEisblau; do
    name=${variant%%:*}
    scheme=${variant#*:}
    # a ReBreeze colour scheme as the whole configuration of colours
    cp "$REPO/colors/$scheme.colors" "$TMP/config/kdeglobals"
    printf '\n[Icons]\nTheme=%s\n' "$ICONS" >>"$TMP/config/kdeglobals"
    out=""
    if [ -n "$SHOTS" ]; then out="$SHOTS/$name"; mkdir -p "$out"; fi
    echo "== $name ($scheme)"
    dbus-run-session -- bash -c '
        kwin_wayland --virtual --width 1280 --height 800 --socket rbtest-pk --no-lockscreen >"$1/kwin.log" 2>&1 &
        K=$!
        sleep 3
        LANGUAGE=${REBREEZE_TEST_LANGUAGE:-en} QT_FORCE_STDERR_LOGGING=1 WAYLAND_DISPLAY=rbtest-pk QT_QPA_PLATFORM=wayland \
            REBREEZE_POLKIT_TEST="$2" REBREEZE_POLKIT_SHOTS="$4" timeout ${REBREEZE_TEST_TIMEOUT:-60} "$3" >"$1/app.log" 2>&1
        echo $? >"$1/status"
        # the services first, then KWin: else they abort, and every crash is
        # reported to the real session
        for p in $(pgrep -u "$(id -u)"); do
            [ "$p" = $$ ] || [ "$p" = "$K" ] && continue
            tr "\0" "\n" <"/proc/$p/environ" 2>/dev/null | grep -qxF "DBUS_SESSION_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS" && kill "$p" 2>/dev/null
        done
        sleep 1
        kill $K; sleep 1; kill -9 $K 2>/dev/null
    ' _ "$TMP" "$QML" "$APP" "$out" </dev/null >/dev/null 2>&1

    grep -E "PASS|FAIL|RESULT|SHOT" "$TMP/app.log" | sed -E 's/^.*(PASS|FAIL|RESULT|SHOT)/\1/'
    grep -E "qrc:|TypeError|ReferenceError|file:" "$TMP/app.log" | grep -v /usr/ | sort -u | head -20
    [ -n "$out" ] && cp "$TMP/app.log" "$out/app.log"
    s=$(cat "$TMP/status")
    [ "$s" = 0 ] || status=$s
done
# the real document portal must still be mounted (see CLAUDE.md)
if [ -d "/run/user/$(id -u)/doc" ] && ! findmnt -t fuse.portal "/run/user/$(id -u)/doc" >/dev/null 2>&1; then
    echo "WARNING: /run/user/$(id -u)/doc is no longer a fuse.portal mount – systemctl --user restart xdg-document-portal.service" >&2
fi
exit "$status"
