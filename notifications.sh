#!/usr/bin/env bash
# Build and start ReBreeze Notifications (apps/notifications): the
# notification popups of the desktop in the ReBreeze look, in place of
# Plasma's. Plasma's notification history is not filled while it runs.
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
BUILD="${XDG_CACHE_HOME:-$HOME/.cache}/rebreeze/notifications-build"
UNIT=rebreeze-notifications.service
UNITDIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"

# Plasma holds org.freedesktop.Notifications and allows no takeover: it
# gives the name up only when plasmashell quits. A short restart of
# plasmashell hands it to us (we wait in the queue, --replace).
restart_plasma() {
    systemctl --user restart plasma-plasmashell.service 2>/dev/null \
        || { kquitapp6 plasmashell >/dev/null 2>&1; setsid -f plasmashell >/dev/null 2>&1; }
}
owner() {
    busctl --user status org.freedesktop.Notifications 2>/dev/null | sed -n 's/^Comm=//p'
}

build() {
    if ! podman container exists "$TOOLBOX" 2>/dev/null; then
        echo "Toolbox \"$TOOLBOX\" does not exist – see the comment at the top of settings.sh." >&2
        exit 1
    fi
    toolbox run -c "$TOOLBOX" bash -c "
        cmake -S '$PWD/apps/notifications' -B '$BUILD' -G Ninja \
              -DCMAKE_BUILD_TYPE=RelWithDebInfo -DCMAKE_INSTALL_PREFIX='$PREFIX' >'$BUILD.log' 2>&1 &&
        cmake --build '$BUILD'"
}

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
        if command -v cmake >/dev/null; then
            cmake --install "$BUILD" >/dev/null
        else
            toolbox run -c "$TOOLBOX" cmake --install "$BUILD" >/dev/null
        fi
        mkdir -p "$UNITDIR"
        sed "s|@BINDIR@|$PREFIX/bin|" apps/notifications/systemd/$UNIT >"$UNITDIR/$UNIT"
        systemctl --user daemon-reload
        systemctl --user enable --now "$UNIT" >/dev/null
        systemctl --user restart "$UNIT"
        sleep 1
        # now, without signing out: plasmashell lets the name go on restart
        [ "$(owner)" = plasmashell ] && restart_plasma
        echo "• ReBreeze Notifications installed and running; from the next sign-in it starts before Plasma."
        ;;
    uninstall)
        systemctl --user disable --now "$UNIT" >/dev/null 2>&1 || true
        rm -f "$UNITDIR/$UNIT" "$PREFIX/bin/rebreeze-notifications"
        systemctl --user daemon-reload
        restart_plasma
        echo "• ReBreeze Notifications removed; Plasma shows the notifications again."
        ;;
    test)
        build
        exec apps/notifications/tests/run.sh "$BUILD/rebreeze-notifications" "${@:2}"
        ;;
    *)
        sed -n '2,12p' "$0" | sed 's/^# \{0,1\}//'
        exit 1
        ;;
esac
