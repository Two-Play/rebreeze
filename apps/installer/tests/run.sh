#!/bin/bash
# Runs tests/pages.qml in a throw-away session: a nested KWin without its
# own window, a private D-Bus session bus, a private configuration, data
# and runtime folder. The assistant runs as a dry run – it only shows the
# commands, no script of the repository is started.
#
#   apps/installer/tests/run.sh [rebreeze-installer of the test build] [folder for screenshots]
#
# REBREEZE_TEST_SCHEME=light|dark picks the colour scheme (default dark),
# REBREEZE_TEST_LANGUAGE=de the language.
set -u
APP=${1:-${XDG_CACHE_HOME:-$HOME/.cache}/rebreeze/installer-test-build/rebreeze-installer}
# only a test build (cmake -DREBREEZE_TEST_HOOKS=ON, tools/build.sh) obeys
# the test switches; a normal or installed program ignores them
if ! "$APP" --has-test-hooks >/dev/null 2>&1; then
    echo "$APP is no test build (or missing): its test switches are compiled out. Use the test build, ~/.cache/rebreeze/installer-test-build (tools/build.sh: rebreeze_test_build)." >&2
    exit 2
fi
SHOTS=${2:-}
HERE=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$HERE/../../.." && pwd)
QML="$HERE/${REBREEZE_TEST_QML:-pages.qml}"
mkdir -p "$HOME/.cache/rebreeze"
TMP=$(mktemp -d -p "$HOME/.cache/rebreeze" installer-test.XXXXXX)
# the runtime folder short, in /tmp: sockets need a short path
RUN=$(mktemp -d /tmp/rbin.XXXXXX)
# SAFETY: a private D-Bus session can start its own xdg-document-portal,
# which mounts a live view of the user's real files at
# $XDG_RUNTIME_DIR/doc; deleting through that view deletes the real files.
# A plain file "doc" keeps the portal from mounting there, and the clean-up
# never crosses into another file system (rm --one-file-system), after
# unmounting anything that got mounted anyway.
cleanup() {
    for p in $(pgrep -u "$(id -u)"); do
        [ "$p" != $$ ] && (tr '\0' '\n' <"/proc/$p/environ") 2>/dev/null | grep -qxF "XDG_RUNTIME_DIR=$RUN/runtime" && kill "$p" 2>/dev/null
    done
    fusermount3 -u -z "$RUN/runtime/doc" 2>/dev/null
    for d in "$TMP" "$RUN"; do
        if findmnt -rn -o TARGET | grep -qF "$d"; then
            echo "a mount is still below $d – left in place" >&2
        else
            rm -rf --one-file-system "$d"
        fi
    done
}
trap cleanup EXIT
mkdir -p "$TMP/config" "$TMP/cache" "$TMP/state" "$TMP/data/rebreeze/backup" "$TMP/prefix/bin" "$RUN/runtime"
chmod 700 "$RUN/runtime"
: >"$RUN/runtime/doc"   # see SAFETY above

# a system to find: ReBreeze Petrol (dark) installed before, with the Files
# app, and a panel with KDE's taskbar, launcher and tray
case "${REBREEZE_TEST_SCHEME:-dark}" in
    light) cp "$REPO/colors/ReBreezePetrolLight.colors" "$TMP/config/kdeglobals"; scheme=ReBreezePetrolLight ;;
    *)     cp "$REPO/colors/ReBreezePetrol.colors" "$TMP/config/kdeglobals"; scheme=ReBreezePetrol ;;
esac
printf '\n[General]\nColorScheme=%s\n\n[Sounds]\nTheme=ReBreezeAura\n' "$scheme" >>"$TMP/config/kdeglobals"
printf '[Glass]\nTransparency=false\n' >"$TMP/config/rebreezerc"
printf '#!/bin/sh\n' >"$TMP/prefix/bin/rebreeze-files"; chmod +x "$TMP/prefix/bin/rebreeze-files"
cat >"$TMP/config/plasma-org.kde.plasma.desktop-appletsrc" <<'INI'
[Containments][2]
plugin=org.kde.panel

[Containments][2][Applets][3]
plugin=org.kde.plasma.kickoff

[Containments][2][Applets][4]
plugin=org.kde.plasma.icontasks

[Containments][2][Applets][5]
plugin=org.kde.plasma.systemtray
INI

export XDG_RUNTIME_DIR="$RUN/runtime"
export XDG_CONFIG_HOME="$TMP/config" XDG_CACHE_HOME="$TMP/cache" XDG_STATE_HOME="$TMP/state" XDG_DATA_HOME="$TMP/data"
export XDG_CURRENT_DESKTOP=KDE
unset DBUS_SESSION_BUS_ADDRESS
export WAYLAND_DISPLAY=rbtest-in QT_QPA_PLATFORM=wayland
ulimit -c 0
dbus-run-session -- bash -c '
    kwin_wayland --virtual --width 1280 --height 900 --socket rbtest-in --no-lockscreen >"$1/kwin.log" 2>&1 &
    K=$!
    sleep 3
    LANGUAGE=${REBREEZE_TEST_LANGUAGE:-en} QT_FORCE_STDERR_LOGGING=1 WAYLAND_DISPLAY=rbtest-in QT_QPA_PLATFORM=wayland \
        REBREEZE_INSTALLER_TEST="$2" REBREEZE_INSTALLER_SHOTS="$4" REBREEZE_REPO="$5" \
        REBREEZE_INSTALLER_DRYRUN=1 REBREEZE_INSTALLER_FAIL=taskbar REBREEZE_INSTALLER_TOOLBOX=yes \
        REBREEZE_PREFIX="$1/prefix" TOOLBOX=rebreeze-test \
        timeout ${REBREEZE_TEST_TIMEOUT:-90} "$3" >"$1/app.log" 2>&1
    echo $? >"$1/status"
    for p in $(pgrep -u "$(id -u)"); do
        [ "$p" = $$ ] || [ "$p" = "$K" ] && continue
        tr "\0" "\n" <"/proc/$p/environ" 2>/dev/null | grep -qxF "DBUS_SESSION_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS" && kill "$p" 2>/dev/null
    done
    sleep 1
    kill $K; sleep 1; kill -9 $K 2>/dev/null
' _ "$TMP" "$QML" "$APP" "$SHOTS" "$REPO" </dev/null >/dev/null 2>&1

grep -E "PASS|FAIL|RESULT|SHOT" "$TMP/app.log" | sed -E 's/^.*(PASS|FAIL|RESULT|SHOT)/\1/'
grep -E "qrc:|TypeError|ReferenceError|file:" "$TMP/app.log" | grep -v /usr/ | sort -u | head -20
[ -n "${REBREEZE_TEST_KEEPLOG:-}" ] && cp "$TMP/app.log" "$REBREEZE_TEST_KEEPLOG"
# the real document portal must still be mounted (see CLAUDE.md)
if [ -d "/run/user/$(id -u)/doc" ] && ! findmnt -t fuse.portal "/run/user/$(id -u)/doc" >/dev/null 2>&1; then
    echo "WARNING: /run/user/$(id -u)/doc is no longer a fuse.portal mount – systemctl --user restart xdg-document-portal.service" >&2
fi
exit "$(cat "$TMP/status")"
