#!/usr/bin/env bash
# Build, test and install the ReBreeze voice recorder (apps/recorder):
# records from a microphone, plays, trims and cuts recordings.
#
#   ./recorder.sh run           build in the toolbox and start it from the build folder
#   ./recorder.sh install       build and install to ~/.local
#   ./recorder.sh uninstall     remove it again (the recordings stay)
#   ./recorder.sh test [shots]  the unit test and the window test in a throw-away
#                               session with its own sound server and a test
#                               microphone (never the real one), dark, light and German
#
# Built in the same toolbox as the settings app (see settings.sh).
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

TOOLBOX="${TOOLBOX:-rebreeze-dev}"
PREFIX="$HOME/.local"
. tools/build.sh
BUILD=$(rebreeze_build_dir recorder)
# the tests use a build of their own, with the test switches (tools/build.sh)
TEST_BUILD=$(rebreeze_test_build_dir recorder)
DESKTOP=org.kde.rebreeze.recorder.desktop

build() { rebreeze_build apps/recorder "$BUILD"; }
test_build() { rebreeze_test_build apps/recorder "$TEST_BUILD"; }
# installing only copies files into ~/.local: with the host's cmake, or (the
# toolbox shares the home folder) with the toolbox's when the host has none
install_build() { rebreeze_install "$BUILD"; }

case "${1:-}" in
    install)
        build
        install_build
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        kbuildsycoca6 >/dev/null 2>&1 || true
        echo "• ReBreeze voice recorder installed: $PREFIX/bin/rebreeze-recorder"
        ;;
    run)
        build
        exec "$BUILD/rebreeze-recorder" "${@:2}"
        ;;
    uninstall)
        rm -f "$PREFIX/bin/rebreeze-recorder" \
              "$PREFIX/share/applications/$DESKTOP" \
              "$PREFIX/share/locale/de/LC_MESSAGES/rebreeze-recorder.mo"
        update-desktop-database "$PREFIX/share/applications" 2>/dev/null || true
        kbuildsycoca6 >/dev/null 2>&1 || true
        echo "• ReBreeze voice recorder removed (the recordings and ~/.config/rebreeze-recorderrc stay)"
        # the shared library goes with the last app that used it
        rebreeze_uninstalled recorder
        ;;
    test)
        test_build
        SHOTS="${2:-}"
        status=0
        echo "• logic (unit test)"
        # its settings go to a throw-away folder, never the user's
        UNIT=$(mktemp -d /tmp/rbrecunit.XXXXXX)
        out=$(toolbox run -c "$TOOLBOX" bash -c "cd '$TEST_BUILD' && HOME='$UNIT' XDG_CONFIG_HOME='$UNIT/config' XDG_DATA_HOME='$UNIT/data' XDG_CACHE_HOME='$UNIT/cache' QT_QPA_PLATFORM=offscreen LANGUAGE=en ./recordertest" 2>&1) || status=1
        rm -rf --one-file-system "$UNIT"
        grep -E "^(FAIL|Totals)|Loc:|Actual|Expected" <<<"$out" || true
        for run in dark light de; do
            echo "• window: $run"
            case $run in
                dark) env=() ;;
                light) env=(REBREEZE_TEST_SCHEME=light) ;;
                de) env=(REBREEZE_TEST_LANGUAGE=de) ;;
            esac
            out=$(env "${env[@]}" ${SHOTS:+REBREEZE_TEST_LOG="$SHOTS/$run.log"} apps/recorder/tests/run.sh "$TEST_BUILD/rebreeze-recorder" ${SHOTS:+"$SHOTS/$run"} 2>&1) || status=1
            grep -E "FAIL|RESULT|WARNING|Error" <<<"$out" || true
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
