#!/usr/bin/env bash
# Build and install the ReBreeze polkit agent (apps/polkitagent): the
# "administrator password" prompt of the session in the ReBreeze look.
#
#   ./polkitagent.sh install     build in the toolbox, install to ~/.local and
#                                start it instead of KDE's agent (now and at
#                                every login)
#   ./polkitagent.sh run         build and start it from the build folder;
#                                KDE's agent pauses meanwhile (polkitd takes
#                                only one agent per session)
#   ./polkitagent.sh test        build and run the tests in a throw-away
#                                session (no polkitd, no password helper)
#   ./polkitagent.sh uninstall   remove it, KDE's agent comes back
#
# KDE starts its agent as the systemd user service plasma-polkit-agent.service.
# install puts a drop-in next to it that starts this program instead;
# uninstall removes the drop-in, so KDE's own unit is never changed.
# Built in the same toolbox as the settings app (see settings.sh).
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

TOOLBOX="${TOOLBOX:-rebreeze-dev}"
PREFIX="$HOME/.local"
CONF="${XDG_CONFIG_HOME:-$HOME/.config}"
. tools/build.sh
BUILD=$(rebreeze_build_dir polkitagent)
# the tests use a build of their own, with the test switches (tools/build.sh)
TEST_BUILD=$(rebreeze_test_build_dir polkitagent)
UNIT=plasma-polkit-agent.service
DROPIN="$CONF/systemd/user/$UNIT.d/rebreeze.conf"

build() { rebreeze_build apps/polkitagent "$BUILD"; }
test_build() { rebreeze_test_build apps/polkitagent "$TEST_BUILD"; }
install_build() { rebreeze_install "$BUILD"; }
# the agent of the session again, with the unit as it is now
restart_agent() {
    systemctl --user daemon-reload
    if systemctl --user is-active --quiet "$UNIT" || [[ "${1:-}" == start ]]; then
        systemctl --user restart "$UNIT" || true
    fi
}

case "${1:-}" in
    install)
        build
        install_build
        mkdir -p "$(dirname "$DROPIN")"
        # the empty ExecStart= clears KDE's command; systemd waits for the
        # bus name the program takes on the session bus (Type=dbus)
        cat >"$DROPIN" <<UNIT
# ReBreeze: the polkit agent of the session (polkitagent.sh uninstall removes this)
[Unit]
Description=ReBreeze PolicyKit Authentication Agent

[Service]
ExecStart=
ExecStart=$PREFIX/bin/rebreeze-polkit-agent
BusName=org.kde.rebreeze.polkitagent
UNIT
        restart_agent start
        sleep 1
        if systemctl --user is-active --quiet "$UNIT"; then
            echo "• ReBreeze polkit agent installed and running: $PREFIX/bin/rebreeze-polkit-agent"
        else
            # a session without any agent cannot ask for a password: KDE's agent back
            echo "• ReBreeze polkit agent did not start – see: journalctl --user -u $UNIT" >&2
            rm -f "$DROPIN"
            rmdir "$(dirname "$DROPIN")" 2>/dev/null || true
            restart_agent start
            echo "• The drop-in was removed again, KDE's agent is back" >&2
            exit 1
        fi
        ;;
    run)
        build
        # polkitd takes one agent per session: KDE's pauses while this runs
        if systemctl --user is-active --quiet "$UNIT"; then
            echo "• Stopping KDE's agent while this one runs (it comes back on quit)"
            systemctl --user stop "$UNIT"
            trap 'echo "• KDE agent is back"; systemctl --user start "$UNIT"' EXIT
        fi
        trap 'exit 0' INT TERM
        echo "• Running. Try it in another terminal with: pkexec true   (quit with Ctrl+C)"
        "$BUILD/rebreeze-polkit-agent" "${@:2}"
        ;;
    test)
        test_build
        exec apps/polkitagent/tests/run.sh "$TEST_BUILD/rebreeze-polkit-agent" "${@:2}"
        ;;
    uninstall)
        rm -f "$DROPIN"
        rmdir "$(dirname "$DROPIN")" 2>/dev/null || true
        # KDE's agent back (it stops ours: the same unit)
        restart_agent start
        rm -f "$PREFIX/bin/rebreeze-polkit-agent" \
              "$PREFIX/share/applications/org.kde.rebreeze.polkitagent.desktop" \
              "$PREFIX/share/locale/de/LC_MESSAGES/rebreeze-polkit-agent.mo"
        echo "• ReBreeze polkit agent removed, KDE's agent is back"
        # the shared library goes with the last app that used it
        rebreeze_uninstalled polkitagent
        ;;
    *) sed -n '2,19p' "$0"; exit 1 ;;
esac
