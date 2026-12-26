#!/usr/bin/env bash
# Build, test and install ReBreeze Storage (apps/storage): what takes space
# on the disks, and a safe clean-up.
#
#   ./storage.sh run           build in the toolbox and start it from the build folder
#   ./storage.sh install       build, install to ~/.local, and set up the hourly
#                              systemd user timer (automatic clean-up when it is
#                              turned on in the app, and the low-space warning)
#   ./storage.sh uninstall     stop the timer and remove everything again
#   ./storage.sh test [shots]  the unit test and the window test in throw-away
#                              sessions with a fake home and fake system tools,
#                              dark, light and German
#
# Built in the same toolbox as the settings app (see settings.sh).
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

TOOLBOX="${TOOLBOX:-rebreeze-dev}"
PREFIX="$HOME/.local"
. tools/build.sh
BUILD=$(rebreeze_build_dir storage)
# the tests use a build of their own, with the test switches (tools/build.sh)
TEST_BUILD=$(rebreeze_test_build_dir storage)
DESKTOP=org.kde.rebreeze.storage.desktop
UNITDIR="${XDG_CONFIG_HOME:-$HOME/.config}/systemd/user"

build() { rebreeze_build apps/storage "$BUILD"; }
test_build() { rebreeze_test_build apps/storage "$TEST_BUILD"; }
# installing only copies files into ~/.local: with the host's cmake, or (the
# toolbox shares the home folder) with the toolbox's when the host has none;
# never a test build
install_build() { rebreeze_install "$BUILD"; }

case "${1:-}" in
    install)
        build
        install_build
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        kbuildsycoca6 >/dev/null 2>&1 || true
        mkdir -p "$UNITDIR"
        sed "s|@BINDIR@|$PREFIX/bin|" apps/storage/systemd/rebreeze-storage.service >"$UNITDIR/rebreeze-storage.service"
        cp apps/storage/systemd/rebreeze-storage.timer "$UNITDIR/rebreeze-storage.timer"
        systemctl --user daemon-reload
        systemctl --user enable --now rebreeze-storage.timer >/dev/null
        echo "• ReBreeze storage installed: $PREFIX/bin/rebreeze-storage"
        echo "  every hour it checks the disks (rebreeze-storage.timer); the automatic"
        echo "  clean-up runs only once it is turned on in the app"
        ;;
    run)
        build
        exec "$BUILD/rebreeze-storage" "${@:2}"
        ;;
    uninstall)
        systemctl --user disable --now rebreeze-storage.timer >/dev/null 2>&1 || true
        rm -f "$UNITDIR/rebreeze-storage.timer" "$UNITDIR/rebreeze-storage.service"
        systemctl --user daemon-reload 2>/dev/null || true
        rm -f "$PREFIX/bin/rebreeze-storage" \
              "$PREFIX/share/applications/$DESKTOP" \
              "$PREFIX/share/locale/de/LC_MESSAGES/rebreeze-storage.mo"
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        kbuildsycoca6 >/dev/null 2>&1 || true
        echo "• ReBreeze storage removed (its settings stay in ~/.config/rebreeze-storagerc)"
        # the shared library goes with the last app that used it
        rebreeze_uninstalled storage
        ;;
    test)
        test_build
        SHOTS="${2:-}"
        status=0
        echo "• logic (unit test, fake home and fake tools)"
        apps/storage/tests/run.sh unit "$TEST_BUILD/storagetest" || status=1
        for run in dark light de; do
            echo "• window: $run"
            case $run in
                dark) env=() ;;
                light) env=(REBREEZE_TEST_SCHEME=light) ;;
                de) env=(REBREEZE_TEST_LANGUAGE=de) ;;
            esac
            env "${env[@]}" ${SHOTS:+REBREEZE_TEST_LOG="$SHOTS/$run.log"} \
                apps/storage/tests/run.sh window "$TEST_BUILD/rebreeze-storage" ${SHOTS:+"$SHOTS/$run"} || status=1
        done
        # the tests must never touch the user's document portal
        if [ -d "/run/user/$(id -u)/doc" ] && ! findmnt "/run/user/$(id -u)/doc" >/dev/null 2>&1; then
            echo "WARNING: the document portal is not mounted any more – systemctl --user restart xdg-document-portal.service" >&2
            status=1
        fi
        exit $status
        ;;
    *) sed -n '2,12p' "$0"; exit 1 ;;
esac
