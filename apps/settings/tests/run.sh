#!/bin/bash
# Runs tests/pages.qml in a throw-away session: a nested KWin without its
# own window (virtual screen), a private D-Bus session bus, a private
# runtime folder and a private copy of the configuration. The real desktop
# and the real settings are not touched. Needs the app built
# (./settings.sh install).
#
#   apps/settings/tests/run.sh [rebreeze-settings of the test build]
#   REBREEZE_TEST_ISOLATED=0 REBREEZE_TEST_QML=tests/system.qml apps/settings/tests/run.sh
#       (the old, not isolated mode: talks to the real system bus and CUPS and
#       copies the real configuration files; changes the real system for a moment)
#
# The isolated mode below is the default now (REBREEZE_TEST_ISOLATED=0 turns it off).
#   REBREEZE_TEST_ISOLATED=1 REBREEZE_TEST_OUT=folder REBREEZE_TEST_QML=tests/walk.qml apps/settings/tests/run.sh
#       fully cut off: a private home folder, no sound server, an empty
#       system bus of its own (every call to it is recorded), no CUPS, and
#       programs that change the system (pkexec, sudo, passwd, …) replaced;
#       the configuration before and after and the calls go to folder
#   REBREEZE_TEST_INPUT=1 …  the input device pages talk to a stand-in for
#       KWin's devices (tests/fake-input.py: mouse, touchpad, tablet, touch
#       screen) instead of the nested KWin; what they set goes to
#       helper.log
#   REBREEZE_TEST_ISOLATED=1 REBREEZE_TEST_CUPS=1 …  a CUPS server of its
#       own and a cups-pk-helper for it (tests/fake-cups-pk-helper.py):
#       printers a page adds are really added there, never to the system
#   REBREEZE_TEST_ISOLATED=1 REBREEZE_TEST_PACKAGEKIT=1 …  a made-up
#       PackageKit (updates, an offline update, a transaction history) and
#       NetworkManager's metered flag on the private system bus
#       (../store/tests/fake-packagekit.py); what is called goes to
#       packagekit.log. dnf is always tests/fake-dnf.sh (a made-up history)
#   REBREEZE_TEST_SCHEME=dark|light   a ReBreeze colour scheme
#   REBREEZE_TEST_LANGUAGE=de         German, with the translation of the build
#   REBREEZE_TEST_ISOLATED=1 REBREEZE_TEST_BLUEZ=1 …  a made-up BlueZ with
#       one adapter and one device on the private system bus
#       (tests/fake-bluez.py); what is set goes to bluez.log. The app runs
#       in a mount namespace of its own where /dev/rfkill is a file (one
#       Bluetooth device): switching Bluetooth off writes there, never to
#       the real one
#
# Everything is inside one block that bash reads completely before it runs
# it: a running test is not disturbed when this file is changed meanwhile
# (bash otherwise reads scripts piece by piece and would go on at a wrong
# place of the new text).
{
set -u
APP=${1:-${XDG_CACHE_HOME:-$HOME/.cache}/rebreeze/settings-test-build/rebreeze-settings}
# only a test build (cmake -DREBREEZE_TEST_HOOKS=ON, tools/build.sh) obeys
# the test switches; a normal or installed program ignores them
if ! "$APP" --has-test-hooks >/dev/null 2>&1; then
    echo "$APP is no test build (or missing): its test switches are compiled out. Use the test build, ~/.cache/rebreeze/settings-test-build (tools/build.sh: rebreeze_test_build)." >&2
    exit 2
fi
HERE=$(cd "$(dirname "$0")" && pwd)
QML=$(realpath "${REBREEZE_TEST_QML:-$HERE/pages.qml}")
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
mkdir -p "$TMP/config" "$TMP/cache" "$TMP/state" "$TMP/data" "$TMP/runtime" "$TMP/bin"
chmod 700 "$TMP/runtime"
: >"$TMP/runtime/doc"   # see SAFETY above
ISOLATED=${REBREEZE_TEST_ISOLATED:-1}
[ "$ISOLATED" = 0 ] && ISOLATED=
# a copy of the files the pages read, so they start from realistic values:
# only in the old mode; isolated, the pages start from nothing but the
# made-up files (no real file of the user is copied)
[ -z "$ISOLATED" ] && for f in plasma-welcomerc kwinrc plasmanotifyrc kcminputrc kxkbrc kscreenlockerrc powerdevilrc kdeglobals mimeapps.list kglobalshortcutsrc; do
    [ -f "$HOME/.config/$f" ] && cp "$HOME/.config/$f" "$TMP/config/"
done
REPO=$(cd "$HERE/../../.." && pwd)
case "${REBREEZE_TEST_SCHEME:-}" in
    light) cp "$REPO/colors/ReBreezePetrolLight.colors" "$TMP/config/kdeglobals" ;;
    dark)  cp "$REPO/colors/ReBreezePetrol.colors" "$TMP/config/kdeglobals" ;;
esac
# the translation of the build, in the private data folder (before an installed one)
MO="$(dirname "$APP")/rebreeze-settings.mo"
[ -f "$MO" ] && mkdir -p "$TMP/data/locale/de/LC_MESSAGES" && cp "$MO" "$TMP/data/locale/de/LC_MESSAGES/"
REAL_RUNTIME=${XDG_RUNTIME_DIR:-/run/user/$(id -u)}
REAL_BUS=${DBUS_SESSION_BUS_ADDRESS:-unix:path=$REAL_RUNTIME/bus}
# only the sound server is shared (the pages read it); not the real bus,
# systemd, the real screen or anything else in the runtime folder
INPUT=${REBREEZE_TEST_INPUT:+$HERE/fake-input.py}
[ -n "$INPUT" ] && export REBREEZE_INPUT_SERVICE=org.rebreeze.FakeInput
OUT=${REBREEZE_TEST_OUT:-}
if [ -z "$ISOLATED" ]; then
    for f in pipewire-0 pulse; do
        [ -e "$REAL_RUNTIME/$f" ] && ln -s "$REAL_RUNTIME/$f" "$TMP/runtime/$f"
    done
fi
# no way to the real user services manager or login session
for p in systemctl loginctl systemd-run; do
    printf '#!/bin/sh\necho "test session: %s is blocked" >&2\nexit 1\n' "$p" >"$TMP/bin/$p"
    chmod +x "$TMP/bin/$p"
done
# dnf: a made-up history, nothing else (never the real system's)
cp "$HERE/fake-dnf.sh" "$TMP/bin/dnf"

if [ -n "$ISOLATED" ]; then
    # programs that change the system or reach out: recorded, never run
    for p in pkexec sudo su passwd chsh chfn usermod useradd userdel gpasswd lpadmin cupsenable cupsdisable cupsaccept cupsreject \
             curl snap fwupdmgr boltctl rfkill bluetoothctl xrdb pw-play paplay pactl wpctl ddcutil shutdown reboot; do
        printf '#!/bin/sh\necho "%s $*" >>"%s/blocked.log"\nexit 1\n' "$p" "$TMP" >"$TMP/bin/$p"
        chmod +x "$TMP/bin/$p"
    done
    mkdir -p "$TMP/home"
    # an empty system bus of its own; NetworkManager, logind, UDisks,
    # polkit … are not there, and every call to it is written down.
    # SAFETY: with no service folders, so it can start nothing: as a plain
    # "--session" bus it started portals on a call, with the real runtime
    # folder, and the document portal of the real session was unmounted
    printf '<busconfig><type>session</type><listen>unix:path=%s</listen><policy context="default"><allow send_destination="*" eavesdrop="true"/><allow eavesdrop="true"/><allow own="*"/></policy></busconfig>\n' \
        "$TMP/runtime/system_bus" >"$TMP/sysbus.conf"
    XDG_RUNTIME_DIR="$TMP/runtime" dbus-daemon --config-file="$TMP/sysbus.conf" --fork --print-pid >"$TMP/sysbus.pid" 2>/dev/null
    export DBUS_SYSTEM_BUS_ADDRESS="unix:path=$TMP/runtime/system_bus" CUPS_SERVER="$TMP/runtime/no-cups" HOME="$TMP/home"
    dbus-monitor --address "$DBUS_SYSTEM_BUS_ADDRESS" >"$TMP/sysbus.log" 2>&1 &
    MON=$!
    # REBREEZE_TEST_CUPS=1: a CUPS server of its own (as this user, on a
    # socket in the throw-away folder, no browsing for network printers)
    # and a cups-pk-helper on the private bus that adds and removes
    # printers there through lpadmin (tests/fake-cups-pk-helper.py)
    if [ -n "${REBREEZE_TEST_CUPS:-}" ]; then
        C="$TMP/cups"
        mkdir -p "$C/etc" "$C/spool" "$C/cache" "$C/log" "$C/run"
        printf 'Listen %s\nLogLevel warn\nBrowsing No\nBrowseLocalProtocols none\n<Location />\nOrder allow,deny\nAllow all\n</Location>\n<Policy default>\n<Limit All>\nOrder deny,allow\n</Limit>\n</Policy>\nDefaultPolicy default\n' \
            "$C/run/cups.sock" >"$C/etc/cupsd.conf"
        printf 'ServerRoot %s/etc\nRequestRoot %s/spool\nCacheDir %s/cache\nStateDir %s/run\nTempDir %s/spool\nErrorLog %s/log/error_log\nAccessLog %s/log/access_log\nPageLog %s/log/page_log\nFileDevice Yes\nSystemGroup %s\nUser %s\nGroup %s\n' \
            "$C" "$C" "$C" "$C" "$C" "$C" "$C" "$C" "$(id -gn)" "$(id -un)" "$(id -gn)" >"$C/etc/cups-files.conf"
        cupsd -f -c "$C/etc/cupsd.conf" -s "$C/etc/cups-files.conf" &
        CUPSD=$!
        export CUPS_SERVER="$C/run/cups.sock"
        for i in 1 2 3 4 5 6 7 8 9 10; do [ -S "$CUPS_SERVER" ] && break; sleep 0.5; done
        python3 "$HERE/fake-cups-pk-helper.py" "$TMP/cups.log" 2>>"$TMP/cups.log" &
        CUPSHELPER=$!
        for i in 1 2 3 4 5 6 7 8 9 10; do grep -q READY "$TMP/cups.log" 2>/dev/null && break; sleep 0.5; done
    fi
    # REBREEZE_TEST_PACKAGEKIT=1: a made-up PackageKit (and NetworkManager's
    # metered flag) on that bus (../store/tests/fake-packagekit.py)
    if [ -n "${REBREEZE_TEST_PACKAGEKIT:-}" ]; then
        python3 "$HERE/../../store/tests/fake-packagekit.py" "$TMP/packagekit.log" --metered "${REBREEZE_TEST_METERED:-4}" 2>>"$TMP/packagekit.log" &
        FAKEPK=$!
        for i in 1 2 3 4 5 6 7 8 9 10; do grep -q READY "$TMP/packagekit.log" 2>/dev/null && break; sleep 0.5; done
    fi
    # REBREEZE_TEST_BLUEZ=1: a made-up BlueZ on that bus (tests/fake-bluez.py)
    if [ -n "${REBREEZE_TEST_BLUEZ:-}" ]; then
        python3 "$HERE/fake-bluez.py" "$TMP/bluez.log" 2>>"$TMP/bluez.log" &
        BLUEZ=$!
        for i in 1 2 3 4 5 6 7 8 9 10; do grep -q READY "$TMP/bluez.log" 2>/dev/null && break; sleep 0.5; done
        # BluezQt switches Bluetooth on and off through /dev/rfkill: the app
        # gets a file in its place (in a mount namespace of its own) holding
        # one unblocked Bluetooth device; what it writes stays in that file
        python3 -c 'import struct,sys; open(sys.argv[1],"wb").write(struct.pack("<IBBBB",0,2,0,0,0))' "$TMP/rfkill"
        export RBTEST_RFKILL="$TMP/rfkill"
    fi
    cp -r "$TMP/config" "$TMP/config.before"
fi

# set before the private bus starts: everything it starts on demand (kded6,
# kactivitymanagerd, …) inherits them, uses the private folders and shows
# its windows in the nested KWin, never on the real screen
export XDG_CONFIG_HOME="$TMP/config" XDG_CACHE_HOME="$TMP/cache" XDG_STATE_HOME="$TMP/state" \
       XDG_DATA_HOME="$TMP/data" XDG_RUNTIME_DIR="$TMP/runtime" PATH="$TMP/bin:$PATH" \
       WAYLAND_DISPLAY="rbtest-pages-$$" QT_QPA_PLATFORM=wayland
unset DISPLAY DBUS_SESSION_BUS_ADDRESS
# a program that crashes in here (a service started after the nested KWin
# went away, a plugin) must not show crash reports in the real session
ulimit -c 0

dbus-run-session -- bash -c '
    export XDG_CURRENT_DESKTOP=KDE
    kwin_wayland --virtual --width 1280 --height 800 --socket "$WAYLAND_DISPLAY" --no-lockscreen >"$1/kwin.log" 2>&1 &
    K=$!
    sleep 3
    [ -n "$5" ] && dbus-monitor --session >"$1/session.log" 2>&1 &
    if [ -n "$6" ]; then
        python3 "$6" "$1/helper.log" 2>>"$1/helper.log" &
        for i in 1 2 3 4 5 6 7 8 9 10; do grep -q READY "$1/helper.log" 2>/dev/null && break; sleep 0.5; done
    fi
    export LANGUAGE=${REBREEZE_TEST_LANGUAGE:-en} QT_FORCE_STDERR_LOGGING=1
        if [ -n "${RBTEST_RFKILL:-}" ]; then
            # never without the stand-in: if it cannot be mounted the app does not start
            REBREEZE_SETTINGS_TEST="$2" timeout ${REBREEZE_TEST_TIMEOUT:-180} \
                unshare --user --map-user="$(id -u)" --map-group="$(id -g)" --mount --keep-caps \
                sh -c "mount --bind \"\$RBTEST_RFKILL\" /dev/rfkill && exec \"\$0\"" "$3" >"$1/app.log" 2>&1
        else
            REBREEZE_SETTINGS_TEST="$2" timeout ${REBREEZE_TEST_TIMEOUT:-180} "$3" >"$1/app.log" 2>&1
        fi
    echo $? >"$1/status"
    # first everything the test session started (services of the private
    # bus, programs the pages started such as kaccess), while the nested
    # KWin still runs: started without it they would crash; never anything
    # on the real bus
    case "$DBUS_SESSION_BUS_ADDRESS" in ""|"$4") ;; *)
        for p in $(pgrep -u "$(id -u)"); do
            [ "$p" = $$ ] || [ "$p" = "$K" ] && continue
            tr "\0" "\n" <"/proc/$p/environ" 2>/dev/null | grep -qxF "DBUS_SESSION_BUS_ADDRESS=$DBUS_SESSION_BUS_ADDRESS" && kill "$p" 2>/dev/null
        done
        sleep 1 ;;
    esac
    kill $K; sleep 1; kill -9 $K 2>/dev/null
 ' _ "$TMP" "$QML" "$APP" "$REAL_BUS" "$ISOLATED" "$INPUT" </dev/null >/dev/null 2>&1

if [ -n "$ISOLATED" ]; then
    kill "$MON" ${BLUEZ:-} ${CUPSHELPER:-} ${CUPSD:-} ${FAKEPK:-} 2>/dev/null
    kill "$(cat "$TMP/sysbus.pid" 2>/dev/null)" 2>/dev/null
    if [ -n "$OUT" ]; then
        mkdir -p "$OUT"
        rm -rf "$OUT/config.before" "$OUT/config.after"
        cp -r "$TMP/config.before" "$OUT/config.before"
        cp -r "$TMP/config" "$OUT/config.after"
        cp "$TMP/sysbus.log" "$TMP/session.log" "$TMP/app.log" "$OUT/" 2>/dev/null
        cp "$TMP/blocked.log" "$TMP/helper.log" "$TMP/bluez.log" "$TMP/packagekit.log" "$TMP/rfkill" "$TMP/cups.log" "$OUT/" 2>/dev/null
        [ -d "$TMP/cups" ] && cp -r "$TMP/cups/etc" "$OUT/cups-etc" 2>/dev/null
        cp -r "$TMP/home" "$OUT/home" 2>/dev/null
    fi
fi
grep -E "PASS|FAIL|RESULT" "$TMP/app.log" | sed -E 's/^.*(PASS|FAIL|RESULT)/\1/'
grep -E "qrc:|TypeError|ReferenceError" "$TMP/app.log" | grep -v /usr/ | sort -u | head -20
exit "$(cat "$TMP/status" 2>/dev/null || echo 1)"
}
