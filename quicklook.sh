#!/usr/bin/env bash
# Build, test and install the ReBreeze quick preview (apps/quicklook): select
# a file in Files, press Space, and a window shows it without starting its app.
#
#   ./quicklook.sh run <file> [--list files…]   build in the toolbox and show a file
#   ./quicklook.sh install       build and install to ~/.local, with "Preview" in
#                                Dolphin's context menu (a service menu)
#   ./quicklook.sh uninstall     remove everything again
#   ./quicklook.sh test [shots]  the window test in a throw-away session with
#                                test files of every kind, dark, light and German
#
# Built in the same toolbox as the settings app (see settings.sh).
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

TOOLBOX="${TOOLBOX:-rebreeze-dev}"
PREFIX="$HOME/.local"
. tools/build.sh
BUILD=$(rebreeze_build_dir quicklook)
# the tests use a build of their own, with the test switches (tools/build.sh)
TEST_BUILD=$(rebreeze_test_build_dir quicklook)
DESKTOP=org.kde.rebreeze.quicklook.desktop
SERVICEMENU=rebreeze-quicklook.desktop

build() { rebreeze_build apps/quicklook "$BUILD"; }
test_build() { rebreeze_test_build apps/quicklook "$TEST_BUILD"; }
# installing only copies files into ~/.local: with the host's cmake, or (the
# toolbox shares the home folder) with the toolbox's when the host has none
install_build() { rebreeze_install "$BUILD"; }

case "${1:-}" in
    install)
        build
        install_build
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        kbuildsycoca6 >/dev/null 2>&1 || true
        echo "• ReBreeze quick preview installed: $PREFIX/bin/rebreeze-quicklook"
        echo "  Space in Files opens it; Dolphin has \"Preview\" in its context menu"
        ;;
    run)
        build
        exec "$BUILD/rebreeze-quicklook" "${@:2}"
        ;;
    uninstall)
        # a running preview goes too
        dbus-send --session --dest=org.kde.rebreeze.quicklook /QuickLook org.kde.rebreeze.QuickLook.hide >/dev/null 2>&1 || true
        rm -f "$PREFIX/bin/rebreeze-quicklook" \
              "$PREFIX/share/applications/$DESKTOP" \
              "$PREFIX/share/kio/servicemenus/$SERVICEMENU" \
              "$PREFIX/share/locale/de/LC_MESSAGES/rebreeze-quicklook.mo"
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        kbuildsycoca6 >/dev/null 2>&1 || true
        echo "• ReBreeze quick preview removed"
        # the shared library goes with the last app that used it
        rebreeze_uninstalled quicklook
        ;;
    test)
        test_build
        SHOTS="${2:-}"
        status=0
        for run in dark light de; do
            echo "• window: $run"
            case $run in
                dark) env=() ;;
                light) env=(REBREEZE_TEST_SCHEME=light) ;;
                de) env=(REBREEZE_TEST_LANGUAGE=de) ;;
            esac
            out=$(env "${env[@]}" ${SHOTS:+REBREEZE_TEST_LOG="$SHOTS/$run.log"} apps/quicklook/tests/run.sh "$TEST_BUILD/rebreeze-quicklook" ${SHOTS:+"$SHOTS/$run"} 2>&1) || status=1
            grep -E "FAIL|RESULT|WARNING|NOTE|Error" <<<"$out" || true
        done
        # the tests must never touch the user's document portal
        if [ -d "/run/user/$(id -u)/doc" ] && ! findmnt "/run/user/$(id -u)/doc" >/dev/null 2>&1; then
            echo "WARNING: the document portal is not mounted any more – systemctl --user restart xdg-document-portal.service" >&2
            status=1
        fi
        exit $status
        ;;
    *) sed -n '2,11p' "$0"; exit 1 ;;
esac
