#!/bin/bash
# Runs tests/pages.qml in a throw-away session: a nested KWin without its
# own window (virtual screen), a private D-Bus session bus and a private
# copy of the configuration. The real desktop and the real settings are
# not touched. Needs the app built (./settings.sh install).
#
#   apps/settings/tests/run.sh [path to rebreeze-settings]
#   REBREEZE_TEST_QML=tests/system.qml apps/settings/tests/run.sh   (changes the real system for a moment)
set -u
APP=${1:-$HOME/.local/bin/rebreeze-settings}
HERE=$(cd "$(dirname "$0")" && pwd)
QML=$(realpath "${REBREEZE_TEST_QML:-$HERE/pages.qml}")
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
mkdir -p "$TMP/config" "$TMP/cache" "$TMP/state" "$TMP/runtime"
chmod 700 "$TMP/runtime"
# a copy of the files the pages read, so they start from realistic values
for f in kwinrc plasmanotifyrc kcminputrc kxkbrc kscreenlockerrc powerdevilrc kdeglobals mimeapps.list kglobalshortcutsrc; do
    [ -f "$HOME/.config/$f" ] && cp "$HOME/.config/$f" "$TMP/config/"
done

dbus-run-session -- bash -c '
    export XDG_CONFIG_HOME="$1/config" XDG_CACHE_HOME="$1/cache" XDG_STATE_HOME="$1/state"
    export XDG_CURRENT_DESKTOP=KDE
    kwin_wayland --virtual --width 1280 --height 800 --socket rbtest-pages --no-lockscreen >"$1/kwin.log" 2>&1 &
    K=$!
    sleep 3
    LANGUAGE=en QT_FORCE_STDERR_LOGGING=1 WAYLAND_DISPLAY=rbtest-pages QT_QPA_PLATFORM=wayland \
        REBREEZE_SETTINGS_TEST="$2" timeout ${REBREEZE_TEST_TIMEOUT:-180} "$3" >"$1/app.log" 2>&1
    echo $? >"$1/status"
    kill $K; sleep 1; kill -9 $K 2>/dev/null
    # services the private bus started (portal, ksecretd, …) outlive it otherwise
    for p in $(pgrep -u "$(id -u)"); do
        tr "\0" "\n" <"/proc/$p/environ" 2>/dev/null | grep -qxF "DBUS_SESSION_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS" && [ "$p" != $$ ] && kill "$p" 2>/dev/null
    done
' _ "$TMP" "$QML" "$APP" </dev/null >/dev/null 2>&1

grep -E "PASS|FAIL|RESULT" "$TMP/app.log" | sed -E 's/^.*(PASS|FAIL|RESULT)/\1/'
grep -E "qrc:|TypeError|ReferenceError" "$TMP/app.log" | grep -v /usr/ | sort -u | head -20
exit "$(cat "$TMP/status")"
