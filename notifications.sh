#!/usr/bin/env bash
# Build and start ReBreeze Notifications (apps/notifications): the
# notification popups of the desktop in the ReBreeze look, in place of
# Plasma's, with its own bell in the tray and a notification centre (the
# history, do not disturb). Plasma's bell is taken out of the tray while it
# is installed.
#
#   ./notifications.sh run         build and start it now in place of Plasma's popups;
#                                  restarts plasmashell (to free the name) and again on quit
#   ./notifications.sh demo        send a few sample notifications
#   ./notifications.sh install     build, install to ~/.local, start with every session
#   ./notifications.sh uninstall   remove it; Plasma's popups come back at once
#   ./notifications.sh test        run its tests in a throw-away session
#
# Built in the same toolbox as the settings app (see settings.sh).
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

TOOLBOX="${TOOLBOX:-rebreeze-dev}"
PREFIX="$HOME/.local"
. tools/build.sh
BUILD=$(rebreeze_build_dir notifications)
# the tests use a build of their own, with the test switches (tools/build.sh)
TEST_BUILD=$(rebreeze_test_build_dir notifications)
UNIT=rebreeze-notifications.service
UNITDIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"

# Plasma holds org.freedesktop.Notifications and allows no takeover: it
# gives the name up only when plasmashell quits. A short restart of
# plasmashell hands it to us (we wait in the queue, --replace).
restart_plasma() {
    systemctl --user restart plasma-plasmashell.service 2>/dev/null \
        || { kquitapp6 plasmashell >/dev/null 2>&1; setsid -f plasmashell >/dev/null 2>&1; }
}
# the tray: our bell instead of Plasma's (whose history stays empty while
# this service runs); uninstall brings Plasma's back
tray_bell() {
    local ours=$1
    dbus-send --session --print-reply --type=method_call --dest=org.kde.plasmashell /PlasmaShell \
        org.kde.PlasmaShell.evaluateScript "string:panels().forEach(function (p) {
          p.widgets('org.kde.plasma.systemtray').forEach(function (t) {
            t.currentConfigGroup = ['General'];
            function list(key) { var v = t.readConfig(key, []); return (typeof v === 'string' ? v.split(',') : v).filter(function (x) { return x; }); }
            var bell = 'org.kde.plasma.notifications', mine = 'rebreeze-notifications';
            var shown = list('shownItems').filter(function (x) { return x !== mine && x !== bell; });
            var hidden = list('hiddenItems').filter(function (x) { return x !== bell; });
            if ($ours) { shown.push(mine); hidden.push(bell); } else { shown.push(bell); }
            /* without a list of its own the tray loads every widget: then
               Plasma's bell only goes into the hidden ones */
            var extra = list('extraItems');
            if (extra.length) {
              extra = extra.filter(function (x) { return x !== bell; });
              if (!$ours) extra.push(bell);
              t.writeConfig('extraItems', extra);
            }
            t.writeConfig('shownItems', shown);
            t.writeConfig('hiddenItems', hidden);
            t.reloadConfig();
          });
        });" >/dev/null 2>&1 || true
}
owner() {
    busctl --user status org.freedesktop.Notifications 2>/dev/null | sed -n 's/^Comm=//p'
}

build() { rebreeze_build apps/notifications "$BUILD"; }
test_build() { rebreeze_test_build apps/notifications "$TEST_BUILD"; }

case "${1:-}" in
    run)
        build
        "$BUILD/rebreeze-notifications" --replace "${@:2}" &
        pid=$!
        sleep 1
        if [ "$(owner)" = plasmashell ]; then
            echo "• Restarting plasmashell so that it hands over the notifications …"
            restart_plasma
        fi
        # on quit: Plasma's popups come back
        trap 'kill $pid 2>/dev/null; wait $pid 2>/dev/null; echo "• Restarting plasmashell: its popups come back"; restart_plasma' EXIT
        trap 'exit 0' INT TERM
        wait $pid
        ;;
    demo)
        build
        exec "$BUILD/rebreeze-notifications" --demo
        ;;
    install)
        build
        rebreeze_install "$BUILD"
        mkdir -p "$UNITDIR"
        sed "s|@BINDIR@|$PREFIX/bin|" apps/notifications/systemd/$UNIT >"$UNITDIR/$UNIT"
        systemctl --user daemon-reload
        systemctl --user enable --now "$UNIT" >/dev/null
        systemctl --user restart "$UNIT"
        sleep 1
        tray_bell true
        # now, without signing out: plasmashell lets the name go on restart
        [ "$(owner)" = plasmashell ] && restart_plasma
        echo "• ReBreeze Notifications installed and running; from the next sign-in it starts before Plasma."
        ;;
    uninstall)
        systemctl --user disable --now "$UNIT" >/dev/null 2>&1 || true
        rm -f "$UNITDIR/$UNIT" "$PREFIX/bin/rebreeze-notifications" \
              "$PREFIX/share/locale/de/LC_MESSAGES/rebreeze-notifications.mo"
        systemctl --user daemon-reload
        tray_bell false
        restart_plasma
        echo "• ReBreeze Notifications removed; Plasma shows the notifications again."
        # the shared library goes with the last app that used it
        rebreeze_uninstalled notifications
        ;;
    test)
        test_build
        exec apps/notifications/tests/run.sh "$TEST_BUILD/rebreeze-notifications" "${@:2}"
        ;;
    *)
        sed -n '2,14p' "$0" | sed 's/^# \{0,1\}//'
        exit 1
        ;;
esac
