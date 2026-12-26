#!/usr/bin/env bash
# Build, test and install the ReBreeze calculator (apps/calculator).
#
#   ./calculator.sh run           build in the toolbox and start it from the build folder
#   ./calculator.sh install       build in the toolbox, install to ~/.local
#   ./calculator.sh uninstall     remove it again
#   ./calculator.sh test [shots]  the engine's unit test and the window test in
#                                 a throw-away session, dark, light and German
#
# Built in the same toolbox as the settings app (see settings.sh).
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

TOOLBOX="${TOOLBOX:-rebreeze-dev}"
PREFIX="$HOME/.local"
. tools/build.sh
BUILD=$(rebreeze_build_dir calculator)
# the tests use a build of their own, with the test switches (tools/build.sh)
TEST_BUILD=$(rebreeze_test_build_dir calculator)
DESKTOP=org.kde.rebreeze.calculator.desktop

build() { rebreeze_build apps/calculator "$BUILD"; }
test_build() { rebreeze_test_build apps/calculator "$TEST_BUILD"; }
# installing only copies files into ~/.local: with the host's cmake, or (the
# toolbox shares the home folder) with the toolbox's when the host has none
install_build() { rebreeze_install "$BUILD"; }

case "${1:-}" in
    install)
        build
        install_build
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        kbuildsycoca6 >/dev/null 2>&1 || true
        echo "• ReBreeze calculator installed: $PREFIX/bin/rebreeze-calculator"
        ;;
    run)
        build
        exec "$BUILD/rebreeze-calculator" "${@:2}"
        ;;
    uninstall)
        rm -f "$PREFIX/bin/rebreeze-calculator" \
              "$PREFIX/share/applications/$DESKTOP" \
              "$PREFIX/share/locale/de/LC_MESSAGES/rebreeze-calculator.mo"
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        kbuildsycoca6 >/dev/null 2>&1 || true
        echo "• ReBreeze calculator removed"
        # the shared library goes with the last app that used it
        rebreeze_uninstalled calculator
        ;;
    test)
        test_build
        SHOTS="${2:-}"
        status=0
        echo "• engine"
        # in a test home of its own, never in the user's settings and session
        unithome=$(mktemp -d /tmp/rbcalc-unit.XXXXXX)
        toolbox run -c "$TOOLBOX" bash -c "cd '$TEST_BUILD' && HOME='$unithome' XDG_CONFIG_HOME='$unithome/config' XDG_DATA_HOME='$unithome/data' XDG_CACHE_HOME='$unithome/cache' QT_QPA_PLATFORM=offscreen LANGUAGE=en ./enginetest" | tail -2 || status=1
        rm -rf --one-file-system "$unithome"
        for run in dark light de; do
            echo "• window: $run"
            case $run in
                dark) env=() ;;
                light) env=(REBREEZE_TEST_SCHEME=light) ;;
                de) env=(REBREEZE_TEST_LANGUAGE=de) ;;
            esac
            out=$(env "${env[@]}" apps/calculator/tests/run.sh "$TEST_BUILD/rebreeze-calculator" ${SHOTS:+"$SHOTS/$run"} 2>&1) || status=1
            grep -E "FAIL|RESULT|WARNING|Error" <<<"$out" || true
        done
        # the tests must never touch the user's document portal
        if [ -d "/run/user/$(id -u)/doc" ] && ! findmnt "/run/user/$(id -u)/doc" >/dev/null 2>&1; then
            echo "WARNING: the document portal is not mounted any more – systemctl --user restart xdg-document-portal.service" >&2
            status=1
        fi
        exit $status
        ;;
    *) sed -n '2,8p' "$0"; exit 1 ;;
esac
